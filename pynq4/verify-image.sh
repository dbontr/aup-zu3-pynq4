#!/usr/bin/env bash
set -euo pipefail

# This checks disk contents. It cannot establish hardware boot compatibility.
if (( EUID != 0 )) || (( $# != 2 )); then
  echo "Usage (as root): verify-image.sh <raw-sd-image.img> {4GB|8GB}" >&2
  exit 2
fi
image=$(realpath -e -- "$1")
board=$2
case "$board" in
  4GB|8GB) ;;
  *) echo "Choose the physical DDR configuration: 4GB or 8GB" >&2; exit 2 ;;
esac
for tool in python3 mount umount fdtget flock readelf find sha256sum losetup stat fsck.vfat e2fsck modinfo modprobe blkid; do
  command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 2; }
done

# Loop partition mappings can conflict if images are checked concurrently.
exec 9>/run/aup-zu3-image-verify.lock
flock -x 9

offsets=$(python3 - "$image" <<'PY'
import os
import struct
import sys

path = sys.argv[1]
with open(path, "rb") as stream:
    mbr = stream.read(512)
if len(mbr) != 512 or mbr[510:512] != b"\x55\xaa":
    sys.exit("Invalid MBR signature")
parts = []
for index in range(2):
    entry = 446 + 16 * index
    kind = mbr[entry + 4]
    start, count = struct.unpack_from("<II", mbr, entry + 8)
    if not start or not count:
        sys.exit("Missing SD partition")
    if (start + count) * 512 > os.path.getsize(path):
        sys.exit("Partition extends beyond image")
    parts.append((kind, start, count))
if parts[0][0] not in (0x0b, 0x0c) or parts[1][0] != 0x83:
    sys.exit("Expected FAT32 boot and Linux root partitions")
if parts[0][1] + parts[0][2] > parts[1][1]:
    sys.exit("Partitions overlap")
print(parts[0][1] * 512, parts[1][1] * 512)
PY
)
read -r boot_offset root_offset <<< "$offsets"

scratch=$(mktemp -d /tmp/aup-zu3-image-check.XXXXXXXX)
loop_device=
mkdir "$scratch/boot" "$scratch/root"
cleanup() {
  mountpoint -q "$scratch/root" && umount "$scratch/root" || true
  mountpoint -q "$scratch/boot" && umount "$scratch/boot" || true
  [[ -z "$loop_device" ]] || losetup -d "$loop_device" || true
  rmdir "$scratch/boot" "$scratch/root" "$scratch" 2>/dev/null || true
}
trap cleanup EXIT
loop_device=$(losetup --read-only --find --partscan --show "$image")
[[ -b "${loop_device}p1" && -b "${loop_device}p2" ]] || {
  echo "FAIL: loop partitions are unavailable" >&2; exit 1
}
# Validate both filesystem structures without modifying the release image.
fsck.vfat -n "${loop_device}p1" || {
  echo "FAIL: FAT32 boot filesystem consistency check failed" >&2; exit 1
}
e2fsck -fn "${loop_device}p2" || {
  echo "FAIL: ext4 root filesystem consistency check failed" >&2; exit 1
}
printf 'PASS: FAT32 and ext4 filesystem consistency\n'
[[ "$(blkid -p -s LABEL -o value "${loop_device}p1")" == PYNQ ]] || {
  echo "FAIL: unexpected FAT volume label" >&2; exit 1
}
mount -t vfat -o ro "${loop_device}p1" "$scratch/boot"

boot="$scratch/boot"
root="$scratch/root"
for file in BOOT.BIN Image system.dtb extlinux/extlinux.conf; do
  [[ -s "$boot/$file" ]] || { echo "FAIL: missing boot file $file" >&2; exit 1; }
done
grep -q 'kernel /Image' "$boot/extlinux/extlinux.conf"
grep -q 'fdt /system.dtb' "$boot/extlinux/extlinux.conf"
printf 'PASS: FAT32 boot contents\n'

# The boot kernel embeds its configuration between IKCFG markers.
# Validate the actual kernel payload, not only a build-time config fragment.
uio_mode=$(python3 - "$boot/Image" <<'PY'
import gzip
import sys
from pathlib import Path

image = Path(sys.argv[1]).read_bytes()
try:
    begin = image.index(b"IKCFG_ST") + len(b"IKCFG_ST")
    end = image.index(b"IKCFG_ED", begin)
    kernel_config = set(gzip.decompress(image[begin:end]).splitlines())
except (OSError, EOFError, ValueError) as exc:
    sys.exit(f"FAIL: cannot read the embedded kernel configuration: {exc}")
if b"CONFIG_UIO=y" not in kernel_config:
    sys.exit("FAIL: kernel lacks the UIO core")
print("builtin" if b"CONFIG_UIO_PDRV_GENIRQ=y" in kernel_config else "module")
PY
)
printf 'PASS: kernel UIO core available; generic UIO driver mode: %s\n' "$uio_mode"

[[ "$(fdtget -t s "$boot/system.dtb" /fabric@A0000000 compatible)" == generic-uio ]] || {
  echo "FAIL: FPGA fabric UIO device-tree binding is missing" >&2; exit 1;
}
[[ "$(fdtget -t x "$boot/system.dtb" /fabric@A0000000 interrupts)" == "0 59 4" ]] || {
  echo "FAIL: FPGA fabric interrupt routing differs from the board design" >&2; exit 1;
}
bootargs=$(fdtget -t s "$boot/system.dtb" /chosen bootargs)
[[ "$bootargs" == *"uio_pdrv_genirq.of_id="* && "$bootargs" == *"generic-uio"* ]] || {
  echo "FAIL: generic UIO driver is not enabled in kernel boot arguments" >&2; exit 1;
}
printf 'PASS: FPGA fabric interrupt binding and kernel boot arguments\n'


found=$(fdtget -t s "$boot/system.dtb" /chosen pynq_board)
[[ "$found" == "AUP-ZU3-$board" ]] || {
  echo "FAIL: device tree selects $found, expected AUP-ZU3-$board" >&2
  exit 1
}
bank=$(fdtget -t x "$boot/system.dtb" /memory@800000000 reg)
case "$board:$bank" in
  "4GB:8 0 0 80000000"|"8GB:8 0 1 80000000") ;;
  *) echo "FAIL: unexpected high DDR bank: $bank" >&2; exit 1 ;;
esac
printf 'PASS: device-tree board identifier and DDR bank sizing\n'

# Check the other partition after unmounting FAT to avoid overlapping loop mappings.
umount "$scratch/boot"
mount -t ext4 -o ro,noload "${loop_device}p2" "$scratch/root"
printf 'PASS: Linux root filesystem readable\n'
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
bash "$script_dir/resizefs-image.sh" verify "$root"

# Linux cannot launch PID 1 if its ELF interpreter is hidden by /lib.
[[ -L "$root/lib" && "$(readlink -- "$root/lib")" == "usr/lib" ]] || {
  echo "FAIL: /lib is not the merged-/usr link" >&2; exit 1
}
[[ -x "$root/sbin/init" && -x "$root/bin/sh" && -f "$root/lib/ld-linux-aarch64.so.1" ]] || {
  echo "FAIL: init, shell or AArch64 dynamic loader is unavailable" >&2; exit 1
}
[[ -d "$root/lib/modules" ]] || {
  echo "FAIL: Linux kernel modules directory is missing" >&2; exit 1
}
printf 'PASS: AArch64 init, shell, dynamic loader and kernel module paths\n'

# Verify that PID 1 and the fallback shell can execute on Cortex-A53.
for binary in "$root/sbin/init" "$root/bin/sh"; do
  LC_ALL=C readelf -h "$binary" | grep -Eq 'Machine:[[:space:]]*AArch64' || {
    echo "FAIL: $binary does not contain AArch64 machine code" >&2; exit 1
  }
  LC_ALL=C readelf -l "$binary" | grep -Fq 'interpreter: /lib/ld-linux-aarch64.so.1' || {
    echo "FAIL: $binary requests a different ELF interpreter" >&2; exit 1
  }
done
[[ -n "$(find "$root/lib/modules" -mindepth 1 -maxdepth 1 -type d -name '*-xilinx-*' -print -quit)" ]] || {
  echo "FAIL: board-specific Xilinx Linux kernel modules are missing" >&2; exit 1
}
printf 'PASS: AArch64 executable headers and Xilinx kernel modules\n'

metadata=( "$root"/usr/local/share/pynq-venv/lib/python*/site-packages/pynq-4.0.0.dist-info/METADATA )
[[ -f "${metadata[0]}" ]] || {
  echo "FAIL: PYNQ 4.0.0 Python package is absent" >&2
  exit 1
}
printf 'PASS: PYNQ 4.0.0 userspace package\n'

# A working Python package is insufficient if its kernel XRT driver is absent.
shopt -s nullglob
kernel_dirs=( "$root/lib/modules/"*-xilinx-* )
shopt -u nullglob
(( ${#kernel_dirs[@]} == 1 )) || { echo "FAIL: ambiguous Xilinx kernel" >&2; exit 1; }
kernel=${kernel_dirs[0]##*/}
zocl="${kernel_dirs[0]}/extra/zocl.ko"
[[ -s "$zocl" && "$(modinfo -F name "$zocl")" == zocl ]] || {
  echo "FAIL: ZOCL module is unavailable" >&2; exit 1;
}
vermagic=$(modinfo -F vermagic "$zocl")
[[ "${vermagic%% *}" == "$kernel" ]] || {
  echo "FAIL: ZOCL kernel release differs from the image" >&2; exit 1;
}
LC_ALL=C readelf -h "$zocl" | grep -Eq "Machine:[[:space:]]*AArch64" || {
  echo "FAIL: ZOCL module is not AArch64" >&2; exit 1;
}
grep -q "^extra/zocl.ko:" "${kernel_dirs[0]}/modules.dep" || {
  echo "FAIL: ZOCL is not indexed for module loading" >&2; exit 1;
}
grep -Fxq zocl "$root/etc/modules-load.d/pynq-zocl.conf" || {
  echo "FAIL: ZOCL autoload configuration is missing" >&2; exit 1;
}
[[ -x "$root/opt/xilinx/xrt/bin/xclbinutil" ]] || {
  echo "FAIL: XRT metadata utility is missing" >&2; exit 1;
}
grep -Eq "^render:[^:]*:[0-9]+:(.*,)?xilinx(,|$)" "$root/etc/group" || {
  echo "FAIL: xilinx user is not a render-group member" >&2; exit 1;
}
grep -q "^PATH=\"/opt/xilinx/xrt/bin:" "$root/etc/environment" &&
  grep -Fxq "XILINX_XRT=\"/opt/xilinx/xrt\"" "$root/etc/environment" || {
  echo "FAIL: PYNQ startup lacks XRT environment settings" >&2; exit 1;
}
printf "PASS: ZOCL kernel ABI, autoload, render access and XRT utilities\n"

clear_script="$root/usr/local/bin/clear_pl_statefile.sh"
[[ -x "$clear_script" ]] || {
  echo "FAIL: PYNQ PL initialization script is missing" >&2; exit 1
}
python3 - "$clear_script" <<'PY'
from pathlib import Path
import sys

content = Path(sys.argv[1]).read_text()
expected = (
    "set -a\n"
    "source /etc/environment\n"
    "set +a\n"
    "source /etc/profile.d/pynq_venv.sh\n"
)
if content.count(expected) != 1 or "/etc/profile.d/xrt_setup.sh" in content:
    sys.exit("FAIL: PL initialization does not inherit the XRT environment")
PY
printf 'PASS: PYNQ PL startup inherits XRT environment\n'

# A modular generic UIO driver must be ABI-compatible and load during boot
# with the device-tree compatible string, before PYNQ starts.
if [[ "$uio_mode" == module ]]; then
  uio="$root/lib/modules/$kernel/extra/uio_pdrv_genirq.ko"
  [[ -s "$uio" && "$(modinfo -F name "$uio")" == uio_pdrv_genirq ]] || {
    echo "FAIL: generic UIO module is not installed" >&2; exit 1;
  }
  uio_vermagic=$(modinfo -F vermagic "$uio")
  [[ "$uio_vermagic" == "$kernel "* ]] || {
    echo "FAIL: generic UIO module kernel ABI differs from image" >&2; exit 1;
  }
  LC_ALL=C readelf -h "$uio" | grep -Eq 'Machine:[[:space:]]*AArch64' || {
    echo "FAIL: generic UIO module is not AArch64" >&2; exit 1;
  }
  grep -q '^extra/uio_pdrv_genirq.ko:' "$root/lib/modules/$kernel/modules.dep" || {
    echo "FAIL: generic UIO module is not indexed for loading" >&2; exit 1;
  }
  # The EDF module tree can contain another module with the same name.
  # Verify that modprobe selects the ABI-matched module from extra/.
  module_plan=$(modprobe -d "$root" -S "$kernel" --show-depends uio_pdrv_genirq) || {
    echo "FAIL: modprobe cannot resolve generic UIO" >&2; exit 1;
  }
  [[ "$module_plan" == *"/extra/uio_pdrv_genirq.ko"* ]] || {
    echo "FAIL: modprobe selects a different generic UIO module" >&2; exit 1;
  }
  grep -Fxq uio_pdrv_genirq "$root/etc/modules-load.d/pynq-uio.conf" || {
    echo "FAIL: generic UIO boot autoload is missing" >&2; exit 1;
  }
  grep -Fxq 'options uio_pdrv_genirq of_id=generic-uio' \
    "$root/etc/modprobe.d/pynq-uio.conf" || {
    echo "FAIL: generic UIO module lacks the device-tree match parameter" >&2; exit 1;
  }
  unit="$root/etc/systemd/system/jupyter.service.d/10-uio.conf"
  grep -Fxq 'Requires=systemd-modules-load.service' "$unit" &&
    grep -Fxq 'After=systemd-modules-load.service' "$unit" || {
    echo "FAIL: Jupyter can start before generic UIO module loading" >&2; exit 1;
  }
  printf 'PASS: ABI-matched generic UIO module, boot binding and service order\n'
fi
grep -q '^xilinx:' "$root/etc/group" || {
  echo "FAIL: xilinx group is missing" >&2; exit 1;
}
grep -Fxq 'SUBSYSTEM=="uio", KERNEL=="uio[0-9]*", ATTR{name}=="fabric@A0000000", GROUP="xilinx", MODE="0660"' \
  "$root/etc/udev/rules.d/90-pynq-uio.rules" || {
  echo "FAIL: FPGA fabric UIO userspace permissions are not configured" >&2; exit 1;
}
printf 'PASS: restricted FPGA fabric UIO userspace permissions\n'

overlay="$root/usr/local/share/pynq-venv/lib/python3.12/site-packages/pynq/overlays/base"
for name in base.bit base.hwh base.dtbo base.py __init__.py; do
  [[ -s "$overlay/$name" ]] || {
    echo "FAIL: required AUP-ZU3 overlay component $name is absent" >&2
    exit 1
  }
done
case "$board" in
  4GB)
    expected_bit=048d2d718359ecf8751e420d68059388eac972b487f76d778a674009998a32bb
    expected_hwh=3b6242829bc6067996ce7a0c846516d2a13b1ddec7c3b75fddc2d695dbb8778e ;;
  8GB)
    expected_bit=e7873ab6de3feb172129dc24076622bd672e3ad1f371a2ac44936598cc98c519
    expected_hwh=ba3738afaac317870c3e5a80ddb2f0cfb847b0ae7cc8b48ff9e743041e20069c ;;
esac
expected_dtbo=ef2abdc97bc40b898d70c86295663f83e5a9df7eaa9fdcd7eb525e0275c80c37
for item in "bit:$expected_bit" "hwh:$expected_hwh" "dtbo:$expected_dtbo"; do
  suffix=${item%%:*}
  digest=${item#*:}
  [[ "$(sha256sum -- "$overlay/base.$suffix" | cut -d ' ' -f1)" == "$digest" ]] || {
    echo "FAIL: AUP-ZU3 $board base.$suffix digest differs from vendor reference" >&2
    exit 1
  }
done
printf 'PASS: manufacturer overlay hashes match the %s DDR variant\n' "$board"

[[ -d "$root/home/xilinx/jupyter_notebooks/base" ]] || {
  echo "FAIL: AUP-ZU3 example notebooks are absent" >&2
  exit 1
}
printf 'PASS: AUP-ZU3 base overlay, Python driver and example notebooks\n'

for service in jupyter.service usbgadget.service; do
  [[ -L "$root/etc/systemd/system/basic.target.wants/$service" ]] || {
    echo "FAIL: $service is not enabled" >&2
    exit 1
  }
done
[[ -x "$root/usr/local/bin/usbgadget" ]] || {
  echo "FAIL: USB gadget initialization is missing" >&2
  exit 1
}
[[ -x "$root/usr/local/bin/usbgadget_stop" ]] || {
  echo "FAIL: USB gadget shutdown handler is missing" >&2; exit 1
}
[[ -f "$root/usr/local/share/fatfs" ]] &&
  (( $(stat -c '%s' "$root/usr/local/share/fatfs") >= 1048576 )) || {
  echo "FAIL: USB gadget FAT backing image is missing or too small" >&2; exit 1
}
[[ -f "$root/usr/lib/systemd/system/usbgadget.service" ]] || {
  echo "FAIL: USB gadget service unit is missing" >&2; exit 1
}
grep -q 'ExecStart=/usr/local/bin/usbgadget' "$root/usr/lib/systemd/system/usbgadget.service"
grep -q 'ExecStop=/usr/local/bin/usbgadget_stop' "$root/usr/lib/systemd/system/usbgadget.service"
grep -q '^INTERFACESv4="usb0"' "$root/etc/default/isc-dhcp-server"
printf 'PASS: Jupyter and USB gadget startup configuration\n'
[[ -f "$root/etc/machine-id" && ! -s "$root/etc/machine-id" ]] || {
  echo "FAIL: generic release image contains an initialized machine ID" >&2; exit 1
}
[[ -L "$root/var/lib/dbus/machine-id" &&
   "$(readlink -- "$root/var/lib/dbus/machine-id")" == /etc/machine-id ]] || {
  echo "FAIL: D-Bus machine ID does not resolve to /etc/machine-id" >&2; exit 1
}
[[ -z "$(find "$root/etc/ssh" -maxdepth 1 -type f -name 'ssh_host_*_key*' -print -quit)" ]] || {
  echo "FAIL: shared SSH host keys are present in the release image" >&2; exit 1
}
hostkey_unit="$root/etc/systemd/system/ssh.service.d/10-host-keys.conf"
[[ -f "$hostkey_unit" && -x "$root/usr/bin/ssh-keygen" ]] &&
  grep -Fxq 'ExecStartPre=/usr/bin/ssh-keygen -A' "$hostkey_unit" &&
  grep -Fxq 'ExecStartPre=/usr/sbin/sshd -t' "$hostkey_unit" || {
  echo "FAIL: SSH host keys are not generated before sshd startup" >&2; exit 1
}
printf 'PASS: per-device machine ID and SSH host-key initialization\n'
echo "STATIC_IMAGE_CHECK=PASS"
