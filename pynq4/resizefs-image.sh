#!/usr/bin/env bash
set -euo pipefail

# Install or verify the first-boot initialization files on a mounted image.
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
(( EUID == 0 && $# == 2 )) || fail 'Usage: resizefs-image.sh {install|verify} <mounted-root>'
mode=$1
[[ "$mode" == install || "$mode" == verify ]] || fail 'Invalid operation'
root=$(realpath -e -- "$2")
[[ "$root" != / ]] && mountpoint -q "$root" || fail 'Expected a mounted image root'
read -r device filesystem < <(findmnt -n -o SOURCE,FSTYPE --target "$root")
[[ "$device" =~ ^/dev/loop[0-9]+(p2)?$ && "$filesystem" == ext4 ]] || fail 'Expected a loop-mounted ext4 image'
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)

[[ -f "$root/etc/environment" && -f "$root/etc/fstab" ]] || fail 'Missing root configuration'
if grep -Eq '^[[:space:]]*(export[[:space:]]+)?RESIZED[[:space:]]*=' "$root/etc/environment"; then
  fail 'Release image already records resize completion'
fi
if grep -Eq '^[[:space:]]*/var/swap([[:space:]]|$)' "$root/etc/fstab"; then
  fail 'Release image contains an initialized swap entry'
fi
for name in var/swap var/.pynq-swap.tmp; do
  [[ ! -e "$root/$name" && ! -L "$root/$name" ]] || fail "Release image contains $name"
done
for tool in python3 findmnt blockdev sfdisk growpart partx dumpe2fs resize2fs fallocate mkswap swapon blkid; do
  found=0
  for dir in usr/bin usr/sbin bin sbin; do
    if [[ -x "$root/$dir/$tool" ]]; then found=1; break; fi
  done
  (( found )) || fail "Missing first-boot tool: $tool"
done
service=usr/lib/systemd/system/resizefs.service
wanted=etc/systemd/system/basic.target.wants/resizefs.service
if [[ "$mode" == install ]]; then
  install -D -m 0755 "$script_dir/resizefs.py" "$root/usr/local/bin/resizefs.py"
  install -D -m 0644 "$script_dir/resizefs.service" "$root/$service"
  install -d -m 0755 "$root/${wanted%/*}"
  [[ ! -e "$root/$wanted" || -L "$root/$wanted" ]] || fail 'Conflicting resizefs service enablement'
  ln -sfn "/$service" "$root/$wanted"
  rm -f -- "$root/usr/local/bin/resizefs.sh"
fi
[[ -x "$root/usr/local/bin/resizefs.py" ]] && cmp -s "$script_dir/resizefs.py" "$root/usr/local/bin/resizefs.py" || fail 'First-boot initialization script differs from source'
cmp -s "$script_dir/resizefs.service" "$root/$service" || fail 'First-boot service differs from source'
[[ -L "$root/$wanted" && "$(readlink -- "$root/$wanted")" == "/$service" ]] || fail 'First-boot service is not enabled'
[[ ! -e "$root/usr/local/bin/resizefs.sh" && ! -L "$root/usr/local/bin/resizefs.sh" ]] || fail 'Obsolete first-boot script is present'
printf 'PASS: pristine first-boot resize and swap initialization\n'
