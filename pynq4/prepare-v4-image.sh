#!/usr/bin/env bash
set -euo pipefail

# Assemble a V4 SD candidate with Real Digital's DDR-specific boot firmware.
usage() {
  echo "Usage: sudo bash prepare-v4-image.sh {4GB|8GB} <pynq4.img> <BOOT.BIN> <output.img> [vendor|sd25]" >&2
  exit 2
}
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

(( EUID == 0 && ($# == 4 || $# == 5) )) || usage
profile=${5:-vendor}
[[ "$profile" == vendor || "$profile" == sd25 ]] || usage
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
variant=$1
case "$variant" in
  4GB) expected_boot_sha=41b4b05b9882eb5d4a6e90f727073b52dbe250b1f6e19c91944b83e41eef99d1 ;;
  8GB) expected_boot_sha=029636a70234fe8be53d9b5aea6a86bcceb0fe92d0c8535cc266cedd3722af2f ;;
  *) usage ;;
esac

for program in python3 sha256sum cmp cp flock mount mountpoint umount realpath stat cut grep mktemp touch losetup e2fsck debugfs blkid; do
  command -v "$program" >/dev/null 2>&1 || fail "Missing tool: $program"
done

source_image=$(realpath -e -- "$2")
vendor_boot=$(realpath -e -- "$3")
output=$(realpath -m -- "$4")
[[ -f "$source_image" && ! -L "$source_image" ]] || fail "Source must be a regular image file"
[[ -f "$vendor_boot" && ! -L "$vendor_boot" ]] || fail "Vendor boot firmware must be a regular file"
[[ "$source_image" != "$output" && "$vendor_boot" != "$output" ]] || fail "Output must differ from inputs"
[[ ! -e "$output" && ! -L "$output" ]] || fail "Output exists"
[[ -d "$(dirname -- "$output")" ]] || fail "Output directory does not exist"

boot_sha=$(sha256sum -- "$vendor_boot" | cut -d ' ' -f1)
if [[ "$profile" == vendor ]]; then
  [[ "$boot_sha" == "$expected_boot_sha" ]] || fail "BOOT.BIN is not the pinned Real Digital $variant V4 firmware"
  [[ "$(stat -c '%s' -- "$vendor_boot")" == 1789376 ]] || fail "Unexpected BOOT.BIN length"
else
  python3 "$script_dir/sd25-boot.py" "$variant" "$vendor_boot" || fail "SD25 firmware verification failed"
fi

# The vendor U-Boot must recognize the PYNQ 4 Image/system.dtb/extlinux layout.
grep -aFq 'bootcmd=run distro_bootcmd' "$vendor_boot" ||
  fail "Vendor bootloader does not use distro boot"
grep -aFq 'boot_syslinux_conf=extlinux/extlinux.conf' "$vendor_boot" ||
  fail "Vendor bootloader does not recognize extlinux.conf"

read -r boot_offset boot_bytes root_offset root_bytes < <(python3 - "$source_image" <<'PY'
import os
import struct
import sys

image = sys.argv[1]
with open(image, "rb") as stream:
    mbr = stream.read(512)
if len(mbr) != 512 or mbr[510:512] != b"\x55\xaa":
    sys.exit("Invalid MBR")
partitions = []
for idx in (0, 1):
    start = 446 + 16 * idx
    kind = mbr[start + 4]
    lba, sectors = struct.unpack_from("<II", mbr, start + 8)
    if lba == 0 or sectors == 0:
        sys.exit("Missing partition")
    partitions.append((kind, lba, sectors))
boot, root = partitions
size = os.path.getsize(image)
if boot[0] not in (0x0B, 0x0C) or root[0] != 0x83:
    sys.exit("Expected FAT32 boot and ext4 root partitions")
if boot[1] + boot[2] > root[1] or (root[1] + root[2]) * 512 > size:
    sys.exit("Invalid partition layout")
if boot[2] * 512 < 1789376 or size < 1073741824:
    sys.exit("Insufficient image capacity")
print(boot[1] * 512, boot[2] * 512, root[1] * 512, root[2] * 512)
PY
)

exec 9>/run/aup-zu3-v4-boot.lock
flock -x 9
work=$(mktemp -d /tmp/aup-zu3-v4-boot.XXXXXXXX)
mkdir "$work/boot" "$work/root"
created=0
success=0
root_device=
cleanup() {
  for part in root boot; do
    if mountpoint -q "$work/$part"; then
      if ! umount "$work/$part"; then
        echo "FAIL: cannot unmount $part partition; output preserved for recovery" >&2
        return 1
      fi
    fi
  done
  if [[ -n "$root_device" ]] && ! losetup -d "$root_device"; then
    echo "FAIL: cannot detach root loop device; output preserved for recovery" >&2
    return 1
  fi
  rm -f -- "$work/resizefs.py" "$work/resizefs.service" "$work/fstab" "$work/resizefs.cmd"
  rmdir "$work/root" "$work/boot" "$work" 2>/dev/null || true
  if (( created && !success )); then rm -f -- "$output"; fi
}
trap cleanup EXIT

created=1
cp --reflink=auto --sparse=always -- "$source_image" "$output"
[[ "$(blkid -p -O "$boot_offset" -S "$boot_bytes" -s LABEL -o value "$output")" == PYNQ ]] || fail "Unexpected FAT volume label"
mount -t vfat -o "rw,loop,noatime,tz=UTC,offset=$boot_offset,sizelimit=$boot_bytes" "$output" "$work/boot"

for name in BOOT.BIN Image system.dtb extlinux/extlinux.conf; do
  [[ -s "$work/boot/$name" ]] || fail "Missing required boot file: $name"
done
grep -Eq '^[[:space:]]*kernel[[:space:]]+/Image([[:space:]]|$)' "$work/boot/extlinux/extlinux.conf" ||
  fail "Unexpected kernel boot path"
grep -Eq '^[[:space:]]*fdt[[:space:]]+/system.dtb([[:space:]]|$)' "$work/boot/extlinux/extlinux.conf" ||
  fail "Unexpected device-tree boot path"

cp -- "$vendor_boot" "$work/boot/BOOT.BIN"
# Pin FAT access and modification dates independently of host time and input metadata.
touch -a -m -d @946684800 -- "$work/boot/BOOT.BIN"
cmp -- "$vendor_boot" "$work/boot/BOOT.BIN" || fail "Boot firmware copy differs from the manufacturer file"
sync
umount "$work/boot"

# Keep ext4 offline during writes: kernel mounts change journal and superblock
# metadata with wall-clock time. Use a fixed release metadata epoch instead.
root_device=$(losetup --find --show --offset "$root_offset" --sizelimit "$root_bytes" "$output")
e2fsck -fn "$root_device"
mount -t ext4 -o ro,noload "$root_device" "$work/root"
bash "$script_dir/resizefs-image.sh" plan "$work/root" "$work"
umount "$work/root"
SOURCE_DATE_EPOCH=1796083200 debugfs -w -f "$work/resizefs.cmd" "$root_device"
e2fsck -fn "$root_device"
losetup -d "$root_device"
root_device=

# Filesystem, DDR variant, kernel ABI, XRT and PYNQ checks remain mandatory.
bash "$script_dir/verify-image.sh" "$output" "$variant"

success=1
printf 'BOOT_PROFILE=%s\nV4_BOOT_SHA256=%s\nIMAGE_SHA256=%s\n' "$profile" "$boot_sha" "$(sha256sum -- "$output" | cut -d ' ' -f1)"
echo STATIC_V4_IMAGE_CHECK=PASS
