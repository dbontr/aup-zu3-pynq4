#!/usr/bin/env bash
# Source this file from an interactive or noninteractive Bash shell.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'Source load-env.sh rather than executing it.\n' >&2
  exit 2
fi

export AMD_EDA_ROOT="${AMD_EDA_ROOT:-/opt/amd}"
vivado_settings="$AMD_EDA_ROOT/Vivado/2024.1/settings64.sh"
vitis_settings="$AMD_EDA_ROOT/Vitis/2024.1/settings64.sh"
petalinux_settings="$AMD_EDA_ROOT/PetaLinux/2024.1/settings.sh"

if [[ -f "$vivado_settings" ]]; then
  # shellcheck disable=SC1090
  source "$vivado_settings"
fi
if [[ -f "$vitis_settings" ]]; then
  # shellcheck disable=SC1090
  source "$vitis_settings"
fi
if [[ -f "$petalinux_settings" ]]; then
  # shellcheck disable=SC1090
  source "$petalinux_settings"
fi
unset vivado_settings vitis_settings petalinux_settings
