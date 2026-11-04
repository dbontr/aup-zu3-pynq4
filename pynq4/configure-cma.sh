#!/usr/bin/env bash
set -euo pipefail

# Configure a 2 GiB CMA pool in the high DDR bank of an AUP-ZU3 8 GB image.
if (( EUID != 0 )) || (( $# != 1 )); then
  echo "Usage (as root): configure-cma.sh <AUP-ZU3-8GB-image.img>" >&2
  exit 2
fi

[[ ! -L "$1" ]] || { echo "Input must not be a symlink" >&2; exit 2; }
image=$(realpath -e -- "$1")
[[ "$image" == *.img && -f "$image" && "$(stat -c '%F' "$image")" == "regular file" ]] || {
  echo "Expected a regular raw image, not a block device or symlink" >&2
  exit 2
}
for tool in python3 mount umount mountpoint fdtget fdtput flock; do
  command -v "$tool" >/dev/null || { echo "Missing: $tool" >&2; exit 2; }
done

offset=$(python3 - "$image" <<'PY'
import os
import struct
import sys

path = sys.argv[1]
with open(path, "rb") as source:
    mbr = source.read(512)
if len(mbr) != 512 or mbr[510:512] != b"\x55\xaa":
    sys.exit("Invalid raw-image MBR")
parts = []
for number in (0, 1):
    entry = 446 + number * 16
    kind = mbr[entry + 4]
    start, size = struct.unpack_from("<II", mbr, entry + 8)
    if size == 0 or (start + size) * 512 > os.path.getsize(path):
        sys.exit("Invalid partition geometry")
    parts.append((kind, start, size))
if parts[0][0] not in (0x0b, 0x0c) or parts[1][0] != 0x83:
    sys.exit("Expected FAT32 boot and Linux root partitions")
if parts[0][1] + parts[0][2] > parts[1][1]:
    sys.exit("Overlapping partitions")
print(parts[0][1] * 512)
PY
)

exec 9>/run/aup-zu3-image-cma.lock
flock -x 9
scratch=$(mktemp -d /tmp/aup-zu3-cma.XXXXXXXX)
cleanup() {
  mountpoint -q "$scratch" && umount "$scratch" || true
  rmdir "$scratch" 2>/dev/null || true
}
trap cleanup EXIT

mount -t vfat -o rw,loop,offset="$offset" "$image" "$scratch"
dt="$scratch/system.dtb"
[[ -s "$dt" ]] || { echo "Missing system.dtb" >&2; exit 1; }
[[ "$(fdtget -t s "$dt" /chosen pynq_board)" == "AUP-ZU3-8GB" ]] || {
  echo "Image is not for the AUP-ZU3 8 GB variant" >&2; exit 1
}
[[ "$(fdtget -t x "$dt" /memory@800000000 reg)" == "8 0 1 80000000" ]] || {
  echo "Image has an unexpected high DDR range" >&2; exit 1
}
if fdtget -l "$dt" /reserved-memory >/dev/null 2>&1; then
  echo "Device tree has explicit reserved-memory nodes; review CMA precedence" >&2
  exit 1
fi
if grep -Eiq '^[[:space:]]*append[[:space:]]+' "$scratch/extlinux/extlinux.conf"; then
  echo "extlinux.conf overrides bootargs; review before modifying CMA" >&2
  exit 1
fi

args=$(fdtget -t s "$dt" /chosen bootargs)
[[ "$args" == *"root=/dev/mmcblk0p2"* && "$args" == *"rootwait"* ]] || {
  echo "Unexpected root boot arguments" >&2; exit 1
}
parameter="cma=2048M@0x800000000-0x900000000"
if [[ " $args " != *" $parameter "* ]]; then
  [[ ! " $args " =~ [[:space:]]cma= ]] || {
    echo "An incompatible CMA parameter already exists" >&2; exit 1
  }
  fdtput -t s "$dt" /chosen bootargs "$args $parameter"
fi
configured=$(fdtget -t s "$dt" /chosen bootargs)
[[ " $configured " == *" $parameter "* ]] || {
  echo "CMA parameter did not persist" >&2; exit 1
}
sync
umount "$scratch"
printf 'CMA_BOOT_PARAMETER=%s\n' "$parameter"
printf 'CMA_BOOT_CONFIG=VERIFIED_OFFLINE\n'
