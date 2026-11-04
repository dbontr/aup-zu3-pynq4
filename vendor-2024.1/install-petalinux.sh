#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
  echo 'Usage: install-petalinux.sh /installers/petalinux-v2024.1-final-installer.run' >&2
  exit 2
fi
if [[ "$EUID" -eq 0 ]]; then
  echo 'PetaLinux installation must run as a non-root user.' >&2
  exit 2
fi
installer="$1"
[[ "$installer" == /installers/petalinux-v2024.1*installer.run ]] || {
  echo 'Select the official PetaLinux 2024.1 installer from /installers.' >&2
  exit 2
}
[[ -f "$installer" ]] || {
  echo 'PetaLinux 2024.1 installer is absent. Download it from AMD under your account.' >&2
  exit 66
}
target="${AMD_EDA_ROOT:-/opt/amd}/PetaLinux/2024.1"
[[ ! -e "$target/settings.sh" ]] || {
  echo 'PetaLinux 2024.1 is already installed. Refusing to overwrite it.' >&2
  exit 73
}
mkdir -p "$target"
# The vendor eSDK stores absolute paths. Always keep the container mount path stable.
exec bash "$installer" --dir "$target" --platform aarch64
