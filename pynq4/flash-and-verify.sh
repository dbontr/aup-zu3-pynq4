#!/usr/bin/env bash
set -euo pipefail

# Qualify a PYNQ image archive and its physical SD-card transfer.
usage() {
  cat >&2 <<'HELP'
Usage:
  flash-and-verify.sh archive <image.img> <image.img.xz> <raw-sha256>
  flash-and-verify.sh flash <image.img> {4GB|8GB} <raw-sha256> <device-by-id> <report-dir>
  flash-and-verify.sh flash-buffered <image.img> {4GB|8GB} <raw-sha256> <device-by-id> <report-dir>
  flash-and-verify.sh verify <image.img> {4GB|8GB} <raw-sha256> <device-by-id> <report-dir>

Both flash modes destroy all data on the selected removable drive.
flash-buffered uses 1 MiB buffered writes plus fsync for troublesome USB readers.
Both modes verify the entire image via direct-I/O readback; a matching hash
is not a substitute for reinserting the card and running verify again.
Use only /dev/disk/by-id/... for the target device.
HELP
  exit 2
}
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
check_tool() { command -v "$1" >/dev/null 2>&1 || fail "Missing program: $1"; }
valid_sha() { [[ "$1" =~ ^[0-9a-f]{64}$ ]]; }
verify_source() {
  local got
  got=$(sha256sum -- "$image" | cut -d ' ' -f1)
  [[ "$got" == "$expected" ]] || fail "Raw image SHA-256 differs from the release digest"
  printf 'SOURCE_SHA256=%s\n' "$got"
}

(( $# >= 1 )) || usage
mode=$1
case "$mode" in
  archive)
    (( $# == 4 )) || usage
    image=$(realpath -e -- "$2")
    archive=$(realpath -e -- "$3")
    expected=$(printf '%s' "$4" | tr '[:upper:]' '[:lower:]')
    valid_sha "$expected" || fail 'Expected SHA-256 must contain 64 hex digits'
    [[ -f "$image" && -f "$archive" ]] || fail 'Files must be regular files'
    for tool in sha256sum xz stat; do check_tool "$tool"; done
    verify_source
    xz -t -- "$archive" || fail 'XZ stream integrity check failed'
    archive_raw_sha=$(xz -dc -- "$archive" | sha256sum | cut -d ' ' -f1)
    [[ "$archive_raw_sha" == "$expected" ]] || fail 'XZ expands to different bytes than the release image'
    printf 'ARCHIVE_SHA256=%s\n' "$(sha256sum -- "$archive" | cut -d ' ' -f1)"
    echo ARCHIVE_CHECK=PASS
    exit 0
    ;;
  flash|flash-buffered|verify) (( $# == 6 )) || usage ;;
  *) usage ;;
esac

(( EUID == 0 )) || fail 'Run as root for SD-media and filesystem checks'
image=$(realpath -e -- "$2")
board=$3
expected=$(printf '%s' "$4" | tr '[:upper:]' '[:lower:]')
device_id=$5
report_dir=$6
[[ -f "$image" && ! -L "$image" ]] || fail 'Image must be a regular file, not a symlink'
[[ "$board" == 4GB || "$board" == 8GB ]] || fail 'Choose 4GB or 8GB'
valid_sha "$expected" || fail 'Expected SHA-256 must contain 64 hex digits'
[[ "$device_id" == /dev/disk/by-id/* && -L "$device_id" ]] || fail 'Use a persistent /dev/disk/by-id/ link'
for tool in sha256sum dd blockdev stat lsblk readlink findmnt awk flock sync; do check_tool "$tool"; done

device=$(readlink -f -- "$device_id")
[[ -b "$device" && "$device" == /dev/* ]] || fail 'Target must be a block device'
[[ "$(lsblk -dnro TYPE -- "$device")" == disk ]] || fail 'Target must be a whole disk, not a partition'
transport=$(lsblk -dnro TRAN -- "$device")
removable=$(lsblk -dnro RM -- "$device")
[[ "$removable" == 1 ]] || fail 'Target is not flagged removable by the kernel'
[[ "$transport" == usb || "$transport" == mmc || -z "$transport" ]] || fail 'Unexpected device transport'
[[ ! "$device_id" =~ -part[0-9]+$ ]] || fail 'Cannot write a partition link'
if lsblk -nrpo MOUNTPOINTS -- "$device" | grep -q '[^[:space:]]'; then
  fail 'Unmount every partition on the removable device first'
fi
image_bytes=$(stat -c '%s' -- "$image")
device_bytes=$(blockdev --getsize64 "$device")
(( image_bytes >= 1073741824 && image_bytes % 512 == 0 )) || fail 'Invalid image size or sector alignment'
(( device_bytes >= image_bytes )) || fail 'Card is smaller than the raw image'
(( device_bytes >= 15000000000 )) || fail 'Use a 16 GB-or-larger SD card'
(( device_bytes <= 274877906944 )) || fail 'Refusing a disk larger than 256 GiB'
[[ -d "$report_dir" && ! -L "$report_dir" ]] || fail 'Report directory must exist and not be a symlink'
report_dir=$(realpath -e -- "$report_dir")

exec 9>/run/aup-zu3-sd-media.lock
flock -n -x 9 || fail 'Another SD-media qualification is running'
verify_source
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
bash "$script_dir/verify-image.sh" "$image" "$board" || fail 'Offline image validation failed'

umask 077
stamp=$(date -u +%Y%m%dT%H%M%SZ)
report="$report_dir/$board-$mode-$stamp.txt"
{
  printf 'MODE=%s\nBOARD=%s\nIMAGE_SHA256=%s\nIMAGE_BYTES=%s\n' "$mode" "$board" "$expected" "$image_bytes"
  printf 'DEVICE_LINK=%s\nDEVICE=%s\nDEVICE_BYTES=%s\n' "$device_id" "$device" "$device_bytes"
  printf 'START_UTC=%s\n' "$(date -u --iso-8601=seconds)"
  printf 'MEDIA_MODEL=%s\n' "$(lsblk -dnro MODEL -- "$device" | xargs)"
} > "$report"

[[ "$(readlink -f -- "$device_id")" == "$device" ]] || fail 'Removable device identity changed'
if lsblk -nrpo MOUNTPOINTS -- "$device" | grep -q '[^[:space:]]'; then
  fail 'A partition became mounted during preflight checks'
fi
if [[ "$mode" == flash || "$mode" == flash-buffered ]]; then
  printf 'Writing %s bytes to %s; existing partitions will be replaced.\n' "$image_bytes" "$device"
  if [[ "$mode" == flash-buffered ]]; then
    echo WRITE_METHOD=buffered | tee -a "$report"
    dd if="$image" of="$device" bs=1M iflag=fullblock conv=fsync status=progress
  else
    echo WRITE_METHOD=direct | tee -a "$report"
    dd if="$image" of="$device" bs=4M iflag=fullblock oflag=direct conv=fsync status=progress
  fi
  sync
  blockdev --flushbufs "$device"
  echo WRITE_AND_FLUSH=PASS | tee -a "$report"
fi

# Direct I/O avoids the host page cache. Read precisely the original image
# length; a larger card will retain an unallocated tail.
actual=$(dd if="$device" bs=4M count="$image_bytes" iflag=direct,fullblock,count_bytes status=progress | sha256sum | cut -d ' ' -f1)
printf 'READBACK_SHA256=%s\n' "$actual" | tee -a "$report"
if [[ "$actual" != "$expected" ]]; then
  echo MEDIA_VERIFICATION=FAIL | tee -a "$report" >&2
  fail 'SD readback differs from the release image; do not boot or publish'
fi
printf 'MEDIA_VERIFICATION=PASS\nEND_UTC=%s\n' "$(date -u --iso-8601=seconds)" | tee -a "$report"
printf 'REPORT=%s\n' "$report"
