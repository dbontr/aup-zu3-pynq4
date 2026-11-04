#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
[[ ${ALLOW_PRIVILEGED_EDA:-} == 1 ]] || { echo 'Set ALLOW_PRIVILEGED_EDA=1 only inside an isolated, authorized EDA guest.' >&2; exit 2; }
: "${XILINX_TOOLS:?Set an absolute directory containing Vivado/Vitis 2025.2}"
: "${XILINXD_LICENSE_FILE:?Set license file/directory or port@host}"
[[ "$XILINX_TOOLS" == /* && -d "$XILINX_TOOLS" ]] || exit 2
[[ -d "$root/upstream/PYNQ/sdbuild" ]] || exit 2
args=(--init --rm --privileged --network host -e XILINX_TOOLS -e XILINXD_LICENSE_FILE -v "$XILINX_TOOLS:$XILINX_TOOLS:ro" -v "$root/upstream/PYNQ:/workspace" -w /workspace/sdbuild)
case "$XILINXD_LICENSE_FILE" in
  *@*) ;;
  /*) [[ -e "$XILINXD_LICENSE_FILE" ]] || exit 2; args+=(-v "$XILINXD_LICENSE_FILE:$XILINXD_LICENSE_FILE:ro") ;;
  *) echo 'Use an absolute license path or port@host' >&2; exit 2 ;;
esac
[[ $# -gt 0 ]] || set -- bash
exec docker run "${args[@]}" local/aup-zu3-pynq4:d90670c69f7b "$@"
