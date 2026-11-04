#!/usr/bin/env bash
set -euo pipefail

mode="${1:-base}"
case "$mode" in
  base|vendor) ;;
  *) echo 'Usage: verify-env.sh [base|vendor]' >&2; exit 2 ;;
esac

# Source /etc/os-release without trusting an arbitrary host release string.
source /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_ID" == 22.04 ]] || {
  echo 'Expected Ubuntu 22.04 user space.' >&2
  exit 1
}
[[ "$(basename "$(readlink -f /bin/sh)")" == bash ]] || {
  echo 'PetaLinux requires /bin/sh to resolve to Bash.' >&2
  exit 1
}
locale -a | grep -qi '^en_US.utf8$'
sudo -n true
for program in bash chrpath cpio diffstat gawk gcc git make python3 socat tar texi2any unzip xz wget; do
  command -v "$program" >/dev/null || {
    echo "Missing host dependency: $program" >&2
    exit 1
  }
done
printf 'BASE=PASS OS=%s VERSION=%s SHELL=bash USER=%s\n' "$ID" "$VERSION_ID" "$(id -un)"

if [[ "$mode" == base ]]; then
  echo 'VENDOR=NOT_CHECKED'
  exit 0
fi

source /usr/local/bin/load-env.sh
missing_vendor=0
if command -v vivado >/dev/null 2>&1; then
  vivado_release="$(vivado -version 2>/dev/null | head -n 1)"
  printf 'VIVADO=%s\n' "$vivado_release"
  [[ "$vivado_release" == *2024.1* ]] || exit 1
else
  echo 'VIVADO=NOT_INSTALLED'
  missing_vendor=1
fi

if command -v vitis >/dev/null 2>&1; then
  vitis_release="$(vitis -version 2>/dev/null | head -n 1)"
  printf 'VITIS=%s\n' "$vitis_release"
  [[ "$vitis_release" == *2024.1* ]] || exit 1
else
  echo 'VITIS=NOT_INSTALLED'
  missing_vendor=1
fi

if command -v petalinux-create >/dev/null 2>&1; then
  printf 'PETALINUX=FOUND PATH=%s\n' "$(command -v petalinux-create)"
  [[ -n "${PETALINUX:-}" && -f "$PETALINUX/settings.sh" ]] || {
    echo 'PetaLinux installation lacks a sourced settings.sh.' >&2
    exit 1
  }
else
  echo 'PETALINUX=NOT_INSTALLED'
  missing_vendor=1
fi

(( missing_vendor == 0 )) || exit 3
