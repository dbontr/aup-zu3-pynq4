#!/usr/bin/env bash
set -euo pipefail

# Assemble a board-specific PYNQ 4 SD image using verified AMD AUP-ZU3 assets.
if (( EUID != 0 || $# < 5 || $# > 6 )); then
  echo "Usage: sudo bash assemble-image.sh {4GB|8GB} <official-3.1.1.img> <pynq-4.0.0.img> <output.img> <zocl.ko> [uio_pdrv_genirq.ko]" >&2
  exit 2
fi
variant=$1
case "$variant" in
  4GB)
    expected_bit=048d2d718359ecf8751e420d68059388eac972b487f76d778a674009998a32bb
    expected_hwh=3b6242829bc6067996ce7a0c846516d2a13b1ddec7c3b75fddc2d695dbb8778e
    ;;
  8GB)
    expected_bit=e7873ab6de3feb172129dc24076622bd672e3ad1f371a2ac44936598cc98c519
    expected_hwh=ba3738afaac317870c3e5a80ddb2f0cfb847b0ae7cc8b48ff9e743041e20069c
    ;;
  *) echo "Unsupported memory variant: $variant" >&2; exit 2 ;;
esac
vendor=$(realpath -e -- "$2")
base=$(realpath -e -- "$3")
output=$(realpath -m -- "$4")
module_src=$(realpath -e -- "$5")
uio_module_src=
if (( $# == 6 )); then
  uio_module_src=$(realpath -e -- "$6")
fi
[[ -f "$vendor" && -f "$base" && -s "$module_src" ]] || exit 2
if [[ -n "$uio_module_src" ]]; then
  [[ -s "$uio_module_src" ]] || exit 2
  [[ "$uio_module_src" != "$module_src" && "$uio_module_src" != "$output" && "$uio_module_src" != "$vendor" && "$uio_module_src" != "$base" ]] || exit 2
fi
[[ ! -e "$output" && ! -L "$output" ]] || { echo "Output exists" >&2; exit 2; }
[[ "$vendor" != "$base" && "$vendor" != "$output" && "$base" != "$output" && "$module_src" != "$output" && "$module_src" != "$vendor" && "$module_src" != "$base" ]] || exit 2
out_dir=$(dirname -- "$output")
[[ -d "$out_dir" ]] || exit 2
for tool in python3 cp mount umount mountpoint sha256sum flock fdtget modinfo depmod readelf; do
  command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 2; }
done

root_offset() {
  python3 - "$1" <<'PY'
import os, struct, sys
path = sys.argv[1]
with open(path, 'rb') as f:
    mbr = f.read(512)
if len(mbr) != 512 or mbr[510:512] != b'\x55\xaa':
    sys.exit("Bad disk image MBR")
parts = []
for index in (0, 1):
    p = 446 + 16 * index
    kind = mbr[p + 4]
    start, length = struct.unpack_from('<II', mbr, p + 8)
    if not start or not length or (start + length) * 512 > os.path.getsize(path):
        sys.exit("Bad disk partition")
    parts.append((kind, start, length))
if parts[0][0] not in (0x0b, 0x0c) or parts[1][0] != 0x83:
    sys.exit("Expected FAT32 boot and ext4 Linux partitions")
if parts[0][1] + parts[0][2] > parts[1][1]:
    sys.exit("Overlapping partitions")
print(parts[1][1] * 512)
PY
}

exec 9>/run/aup-zu3-image-assemble.lock
flock -x 9
free_bytes=$(df -B1 --output=avail "$out_dir" | tail -n 1)
source_bytes=$(stat -c '%s' "$base")
(( free_bytes > source_bytes + 1073741824 )) || {
  echo "Not enough free disk space to assemble the SD image" >&2
  exit 1
}
vendor_offset=$(root_offset "$vendor")
base_offset=$(root_offset "$base")
scratch=$(mktemp -d /tmp/aup-zu3-assemble.XXXXXXXX)
mkdir "$scratch/vendor" "$scratch/target"
created=0
success=0
cleanup() {
  mountpoint -q "$scratch/target" && umount "$scratch/target" || true
  mountpoint -q "$scratch/vendor" && umount "$scratch/vendor" || true
  rmdir "$scratch/target" "$scratch/vendor" "$scratch" 2>/dev/null || true
  if (( created && !success )); then rm -f -- "$output"; fi
}
trap cleanup EXIT

mount -t ext4 -o ro,noload,loop,offset="$vendor_offset" "$vendor" "$scratch/vendor"
asset="$scratch/vendor/usr/local/share/pynq-venv/lib/python3.10/site-packages/pynq/overlays/base"
for file in base.bit base.hwh base.dtbo base.py __init__.py; do
  [[ -s "$asset/$file" ]] || { echo "Missing vendor overlay: $file" >&2; exit 1; }
done
[[ "$(sha256sum "$asset/base.bit" | cut -d ' ' -f1)" == "$expected_bit" ]] || {
  echo "Vendor bitstream does not match the requested DDR variant" >&2; exit 1;
}
[[ "$(sha256sum "$asset/base.hwh" | cut -d ' ' -f1)" == "$expected_hwh" ]] || {
  echo "Vendor hardware description does not match the requested DDR variant" >&2; exit 1;
}
[[ -d "$scratch/vendor/home/xilinx/jupyter_notebooks/base" ]] || exit 1

cp --sparse=always --reflink=auto -- "$base" "$output"
created=1
mount -t ext4 -o rw,loop,offset="$base_offset" "$output" "$scratch/target"
pynq="$scratch/target/usr/local/share/pynq-venv/lib/python3.12/site-packages"
[[ -f "$pynq/pynq-4.0.0.dist-info/METADATA" ]] || {
  echo "Target image does not contain PYNQ 4.0.0" >&2; exit 1;
}
# EDF can install board kernel modules under /lib even when userspace uses
# merged /usr. Preserve the modules and restore the ELF interpreter path.
if [[ -L "$scratch/target/lib" ]]; then
  [[ "$(readlink -- "$scratch/target/lib")" == "usr/lib" ]] || {
    echo "Unexpected /lib symlink in target root filesystem" >&2; exit 1
  }
elif [[ -d "$scratch/target/lib" ]]; then
  [[ -d "$scratch/target/usr/lib" ]] || exit 1
  if [[ -d "$scratch/target/lib/modules" ]]; then
    mkdir -p "$scratch/target/usr/lib/modules"
    for module in "$scratch/target/lib/modules/"*; do
      [[ -e "$module" || -L "$module" ]] || continue
      name=${module##*/}
      [[ ! -e "$scratch/target/usr/lib/modules/$name" && ! -L "$scratch/target/usr/lib/modules/$name" ]] || {
        echo "Conflicting kernel module directory: $name" >&2; exit 1
      }
      mv -- "$module" "$scratch/target/usr/lib/modules/"
    done
    rmdir -- "$scratch/target/lib/modules"
  fi
  rmdir -- "$scratch/target/lib" || {
    echo "Unexpected files under /lib in target root filesystem" >&2; exit 1
  }
  ln -s usr/lib "$scratch/target/lib"
else
  echo "Missing /lib in target root filesystem" >&2; exit 1
fi
[[ -x "$scratch/target/sbin/init" && -x "$scratch/target/bin/sh" && -f "$scratch/target/lib/ld-linux-aarch64.so.1" ]] || {
  echo "Target root filesystem has no working AArch64 init or dynamic loader" >&2; exit 1
}

dest="$pynq/pynq/overlays/base"
install -d -m 0755 "$dest"
cp -a "$asset/." "$dest/"
sed -i '/^import pynq$/i import os' "$dest/base.py"
chown -R root:root "$dest"
python3 -m py_compile "$dest/base.py"
notebooks="$scratch/target/home/xilinx/jupyter_notebooks/base"
install -d -m 0755 "$notebooks"
cp -a "$scratch/vendor/home/xilinx/jupyter_notebooks/base/." "$notebooks/"
uid=$(stat -c '%u' "$scratch/target/home/xilinx")
gid=$(stat -c '%g' "$scratch/target/home/xilinx")
chown -R "$uid:$gid" "$notebooks"

# USB gadget initialization depends on the backing FAT filesystem and a
# shutdown handler. Preserve the EDF payload where it supplies these files.
for file in \
  usr/local/bin/usbgadget \
  usr/local/bin/usbgadget_stop \
  usr/local/share/fatfs \
  etc/default/isc-dhcp-server; do
  if [[ ! -e "$scratch/target/$file" ]]; then
    [[ -s "$scratch/vendor/$file" ]] || {
      echo "Missing PYNQ USB gadget asset: $file" >&2; exit 1
    }
    install -d -m 0755 "$(dirname -- "$scratch/target/$file")"
    cp -a -- "$scratch/vendor/$file" "$scratch/target/$file"
  fi
done
service=usr/lib/systemd/system/usbgadget.service
if [[ ! -s "$scratch/target/$service" ]]; then
  source_service="$scratch/vendor/$service"
  [[ -s "$source_service" ]] ||
    source_service="$scratch/vendor/lib/systemd/system/usbgadget.service"
  [[ -s "$source_service" ]] || {
    echo "Missing PYNQ USB gadget service unit" >&2; exit 1
  }
  install -d -m 0755 "$scratch/target/usr/lib/systemd/system"
  cp -L -- "$source_service" "$scratch/target/$service"
fi
wanted="$scratch/target/etc/systemd/system/basic.target.wants"
install -d -m 0755 "$wanted"
if [[ ! -L "$wanted/usbgadget.service" ]]; then
  [[ ! -e "$wanted/usbgadget.service" ]] || {
    echo "Conflicting USB gadget startup configuration" >&2; exit 1
  }
  ln -s /usr/lib/systemd/system/usbgadget.service "$wanted/usbgadget.service"
fi
# A golden image must not contain identifiers or SSH host keys shared by
# every flashed board. The SSH service creates unique keys before validation.
[[ -x "$scratch/target/usr/bin/ssh-keygen" && -f "$scratch/target/usr/lib/systemd/system/ssh.service" ]] || {
  echo "Missing SSH host-key initialization prerequisites" >&2; exit 1
}
rm -f -- "$scratch/target/etc/ssh"/ssh_host_*_key "$scratch/target/etc/ssh"/ssh_host_*_key.pub
: > "$scratch/target/etc/machine-id"
install -d -m 0755 "$scratch/target/var/lib/dbus" "$scratch/target/etc/systemd/system/ssh.service.d"
rm -f -- "$scratch/target/var/lib/dbus/machine-id"
ln -s /etc/machine-id "$scratch/target/var/lib/dbus/machine-id"
printf '%s\n' '[Service]' 'ExecStartPre=' \
  'ExecStartPre=/usr/bin/ssh-keygen -A' \
  'ExecStartPre=/usr/sbin/sshd -t' \
  > "$scratch/target/etc/systemd/system/ssh.service.d/10-host-keys.conf"

# PYNQ 4 uses the XRT render device for FPGA programming and DMA buffers.
# Install the ZOCL module built for this exact Xilinx kernel and expose XRT
# utilities to both login shells and the Jupyter startup environment.
shopt -s nullglob
kernel_dirs=( "$scratch/target/usr/lib/modules/"*-xilinx-* )
shopt -u nullglob
(( ${#kernel_dirs[@]} == 1 )) || { echo "Expected one Xilinx kernel module tree" >&2; exit 1; }
kernel_dir=${kernel_dirs[0]}
kernel=${kernel_dir##*/}
[[ "$(modinfo -F name "$module_src")" == zocl ]] || { echo "Invalid ZOCL module" >&2; exit 1; }
vermagic=$(modinfo -F vermagic "$module_src")
[[ "${vermagic%% *}" == "$kernel" ]] || { echo "ZOCL kernel version mismatch" >&2; exit 1; }
LC_ALL=C readelf -h "$module_src" | grep -Eq "Machine:[[:space:]]*AArch64" || {
  echo "ZOCL must contain AArch64 code" >&2; exit 1;
}
[[ -x "$scratch/target/opt/xilinx/xrt/bin/xclbinutil" ]] || {
  echo "XRT xclbinutil is missing" >&2; exit 1;
}
install -D -m 0644 "$module_src" "$kernel_dir/extra/zocl.ko"
# The FPGA fabric UIO device must be accessible to the normal PYNQ user,
# whether its platform driver is built into the kernel or modular.
grep -q '^xilinx:' "$scratch/target/etc/group" || {
  echo "Missing xilinx group for UIO device access" >&2; exit 1;
}
install -d -m 0755 "$scratch/target/etc/udev/rules.d"
printf '%s\n' 'SUBSYSTEM=="uio", KERNEL=="uio[0-9]*", ATTR{name}=="fabric@A0000000", GROUP="xilinx", MODE="0660"' \
  > "$scratch/target/etc/udev/rules.d/90-pynq-uio.rules"
if [[ -n "$uio_module_src" ]]; then
  [[ "$(modinfo -F name "$uio_module_src")" == uio_pdrv_genirq ]] || {
    echo "Invalid generic UIO module" >&2; exit 1;
  }
  uio_vermagic=$(modinfo -F vermagic "$uio_module_src")
  [[ "$uio_vermagic" == "$kernel "* ]] || {
    echo "Generic UIO kernel version mismatch" >&2; exit 1;
  }
  LC_ALL=C readelf -h "$uio_module_src" | grep -Eq 'Machine:[[:space:]]*AArch64' || {
    echo "Generic UIO module must contain AArch64 code" >&2; exit 1;
  }
  install -D -m 0644 "$uio_module_src" "$kernel_dir/extra/uio_pdrv_genirq.ko"
  # Keep one loadable implementation of the platform driver. Kernel source
  # images can also carry a differently built copy under kernel/drivers/uio;
  # leaving both can make depmod select that copy instead of the ABI-checked
  # module required by PYNQ fabric interrupts.
  bundled_uio="$kernel_dir/kernel/drivers/uio/uio_pdrv_genirq.ko"
  if [[ -f "$bundled_uio" ]]; then
    [[ "$(modinfo -F name "$bundled_uio")" == uio_pdrv_genirq ]] || {
      echo "Unexpected kernel UIO module" >&2; exit 1;
    }
    [[ "$(modinfo -F vermagic "$bundled_uio")" == "$uio_vermagic" ]] || {
      echo "Bundled UIO kernel ABI mismatch" >&2; exit 1;
    }
    rm -- "$bundled_uio"
    if [[ -f "$kernel_dir/modules.order" ]]; then
      sed -i 's#^kernel/drivers/uio/uio_pdrv_genirq\.ko$#extra/uio_pdrv_genirq.ko#' "$kernel_dir/modules.order"
    fi
  fi
  install -d -m 0755 "$scratch/target/etc/modules-load.d" \
    "$scratch/target/etc/modprobe.d" \
    "$scratch/target/etc/systemd/system/jupyter.service.d"
  printf '%s\n' uio_pdrv_genirq > "$scratch/target/etc/modules-load.d/pynq-uio.conf"
  printf '%s\n' 'options uio_pdrv_genirq of_id=generic-uio' \
    > "$scratch/target/etc/modprobe.d/pynq-uio.conf"
  printf '%s\n' '[Unit]' 'Requires=systemd-modules-load.service' \
    'After=systemd-modules-load.service' \
    > "$scratch/target/etc/systemd/system/jupyter.service.d/10-uio.conf"
fi
depmod -b "$scratch/target" "$kernel"
grep -q "^extra/zocl.ko:" "$kernel_dir/modules.dep" || {
  echo "ZOCL module dependencies are not indexed" >&2; exit 1;
}
if [[ -n "$uio_module_src" ]]; then
  grep -q '^extra/uio_pdrv_genirq.ko:' "$kernel_dir/modules.dep" || {
    echo "Generic UIO module dependencies are not indexed" >&2; exit 1;
  }
fi
install -d -m 0755 "$scratch/target/etc/modules-load.d"
printf "zocl\n" > "$scratch/target/etc/modules-load.d/pynq-zocl.conf"
group_file="$scratch/target/etc/group"
grep -q "^render:" "$group_file" || { echo "Render group is missing" >&2; exit 1; }
if ! grep -Eq "^render:[^:]*:[0-9]+:(.*,)?xilinx(,|$)" "$group_file"; then
  sed -i "/^render:/s/$/,xilinx/; /^render:[^:]*:[^:]*:,xilinx$/s/:,xilinx$/:xilinx/" "$group_file"
fi
grep -Eq "^render:[^:]*:[0-9]+:(.*,)?xilinx(,|$)" "$group_file" || exit 1
env_file="$scratch/target/etc/environment"
[[ -f "$env_file" ]] && grep -q "^PATH=\"" "$env_file" || {
  echo "Expected a PATH setting in /etc/environment" >&2; exit 1;
}
grep -q "^PATH=\"/opt/xilinx/xrt/bin:" "$env_file" ||
  sed -i "s#^PATH=\"#PATH=\"/opt/xilinx/xrt/bin:#" "$env_file"
grep -Fxq "XILINX_XRT=\"/opt/xilinx/xrt\"" "$env_file" ||
  printf "XILINX_XRT=\"/opt/xilinx/xrt\"\n" >> "$env_file"

# systemd services do not inherit /etc/environment. PYNQ's PL cleanup
# script must load the XRT variables before activating the PYNQ virtualenv.
clear_script="$scratch/target/usr/local/bin/clear_pl_statefile.sh"
[[ -x "$clear_script" ]] || {
  echo "Missing PYNQ PL initialization script" >&2; exit 1
}
python3 - "$clear_script" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
content = path.read_text()
old = (
    "source /etc/profile.d/pynq_venv.sh\n"
    "source /etc/profile.d/xrt_setup.sh\n"
)
new = (
    "set -a\n"
    "source /etc/environment\n"
    "set +a\n"
    "source /etc/profile.d/pynq_venv.sh\n"
)
if content.count(old) != 1:
    sys.exit("Unexpected PYNQ PL initialization environment")
path.write_text(content.replace(old, new, 1))
PY
bash -n "$clear_script"

script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
bash "$script_dir/resizefs-image.sh" install "$scratch/target"

umount "$scratch/target"
umount "$scratch/vendor"

bash "$script_dir/verify-image.sh" "$output" "$variant"
success=1
printf 'OUTPUT=%s\n' "$output"
