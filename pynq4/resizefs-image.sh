#!/usr/bin/env bash
set -euo pipefail

# Install, plan an offline install, or verify first-boot initialization.
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
(( EUID == 0 && $# >= 2 )) || fail 'Usage: resizefs-image.sh {install|verify|plan} <mounted-root> [staging-directory]'
mode=$1
case "$mode:$#" in install:2|verify:2|plan:3) ;; *) fail 'Invalid operation';; esac
root=$(realpath -e -- "$2")
[[ "$root" != / ]] && mountpoint -q "$root" || fail 'Expected a mounted image root'
read -r device filesystem < <(findmnt -n -o SOURCE,FSTYPE --target "$root")
[[ "$device" =~ ^/dev/loop[0-9]+(p2)?$ && "$filesystem" == ext4 ]] || fail 'Expected a loop-mounted ext4 image'
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)

[[ -f "$root/etc/environment" && ! -L "$root/etc/environment" ]] || fail 'Missing root environment'
if grep -Eq '^[[:space:]]*(export[[:space:]]+)?RESIZED[[:space:]]*=' "$root/etc/environment"; then
  fail 'Release image already records resize completion'
fi
fstab="$root/etc/fstab"
boot_entry='LABEL=PYNQ /boot vfat defaults,nofail 0 2'
boot_count=0
[[ ! -L "$fstab" ]] || fail 'Unexpected fstab symlink'
if [[ -e "$fstab" ]]; then
  [[ -f "$fstab" ]] || fail 'Invalid fstab'
  if grep -Eq '^[[:space:]]*/var/swap([[:space:]]|$)' "$fstab"; then
    fail 'Release image contains an initialized swap entry'
  fi
  boot_count=$(awk '$1 !~ /^#/ && $2 == "/boot" { n++; if ($1 == "LABEL=PYNQ" && $3 == "vfat") good++ } END { if (n > 1 || n != good) exit 1; print n+0 }' "$fstab") ||
    fail 'Conflicting boot mount in fstab'
fi
[[ "$mode" != verify || "$boot_count" == 1 ]] || fail 'Missing PYNQ boot mount in fstab'
write_fstab() {
  if [[ -f "$fstab" ]]; then cat -- "$fstab"; printf '\n'; fi
  printf '%s\n' "$boot_entry"
}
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
program=usr/local/bin/resizefs.py
obsolete=usr/local/bin/resizefs.sh
if [[ -L "$root/$wanted" ]]; then
  [[ "$(readlink -- "$root/$wanted")" == "/$service" ]] || fail 'Conflicting resizefs service link'
else
  [[ ! -e "$root/$wanted" ]] || fail 'Conflicting resizefs service enablement'
fi

if [[ "$mode" == plan ]]; then
  # Build commands while the image is read-only. Apply them only after unmount.
  stage=$(realpath -e -- "$3")
  [[ -d "$stage" && "$stage" =~ ^/[a-zA-Z0-9_./-]+$ ]] || fail 'Invalid offline staging directory'
  for dir in usr/local/bin usr/lib/systemd/system etc/systemd/system/basic.target.wants; do
    [[ -d "$root/$dir" && ! -L "$root/$dir" ]] || fail "Missing directory: $dir"
  done
  install -m 0755 "$script_dir/resizefs.py" "$stage/resizefs.py"
  install -m 0644 "$script_dir/resizefs.service" "$stage/resizefs.service"
  (
    for name in "$obsolete" "$program" "$service"; do
      [[ ! -L "$root/$name" ]] || fail "Unexpected symlink: $name"
      if [[ -e "$root/$name" ]]; then
        [[ -f "$root/$name" ]] || fail "Unexpected file type: $name"
        printf 'rm /%s\n' "$name"
      fi
    done
    printf 'write %s/resizefs.py /%s\n' "$stage" "$program"
    printf 'write %s/resizefs.service /%s\n' "$stage" "$service"
    if [[ ! -L "$root/$wanted" ]]; then
      printf 'symlink /%s /%s\n' "$wanted" "$service"
    fi
    if [[ "$boot_count" == 0 ]]; then
      ( umask 022; write_fstab > "$stage/fstab" )
      if [[ -f "$fstab" ]]; then printf 'rm /etc/fstab\n'; fi
      printf 'write %s/fstab /etc/fstab\n' "$stage"
    fi
  ) > "$stage/resizefs.cmd"
  exit 0
fi

if [[ "$mode" == install ]]; then
  if [[ "$boot_count" == 0 ]]; then
    if [[ -f "$fstab" ]]; then printf '\n%s\n' "$boot_entry" >> "$fstab"; else ( umask 022; printf '%s\n' "$boot_entry" > "$fstab" ); fi
  fi
  install -D -m 0755 "$script_dir/resizefs.py" "$root/$program"
  install -D -m 0644 "$script_dir/resizefs.service" "$root/$service"
  install -d -m 0755 "$root/${wanted%/*}"
  if [[ ! -L "$root/$wanted" ]]; then ln -s "/$service" "$root/$wanted"; fi
  rm -f -- "$root/$obsolete"
fi
[[ -x "$root/$program" && ! -L "$root/$program" ]] && cmp -s "$script_dir/resizefs.py" "$root/$program" || fail 'First-boot initialization script differs from source'
[[ -f "$root/$service" && ! -L "$root/$service" ]] && cmp -s "$script_dir/resizefs.service" "$root/$service" || fail 'First-boot service differs from source'
[[ "$(stat -c '%a %u:%g' "$root/$program")" == '755 0:0' && "$(stat -c '%a %u:%g' "$root/$service")" == '644 0:0' ]] || fail 'Incorrect first-boot file permissions'
[[ -L "$root/$wanted" && "$(readlink -- "$root/$wanted")" == "/$service" ]] || fail 'First-boot service is not enabled'
[[ ! -e "$root/$obsolete" && ! -L "$root/$obsolete" ]] || fail 'Obsolete first-boot script is present'
printf 'PASS: pristine first-boot resize and swap initialization\n'
