#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 <PYNQ-v4-source> <AUP-ZU3-source> <output-parent>" >&2
  exit 2
fi

pynq=$(realpath "$1")
vendor=$(realpath "$2")
out=$(realpath -m "$3")
pynq_sha=d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f
vendor_sha=4a12dc86e310c696c6466fd96bcb971f76b957c7

[ "$(git -C "$pynq" rev-parse HEAD)" = "$pynq_sha" ] || {
  echo "Expected official PYNQ v4.0.0 tag $pynq_sha" >&2
  exit 1
}
[ "$(git -C "$vendor" rev-parse HEAD)" = "$vendor_sha" ] || {
  echo "Expected official AUP-ZU3 source $vendor_sha" >&2
  exit 1
}

tcl="$vendor/AUP-ZU3/petalinux_bsp/hardware_project/run_create_zynq_ultra_ps.tcl"
dtsi="$vendor/AUP-ZU3/petalinux_bsp/meta-user/recipes-bsp/device-tree/files/system-user.dtsi"
test -s "$tcl" && test -s "$dtsi"
grep -Fq 'set PSU__DDRC__DRAM_WIDTH {8 Bits}' "$tcl"
grep -Fq 'set PSU__DDRC__DRAM_WIDTH {16 Bits}' "$tcl"
grep -Fq 'set PSU__DDRC__BG_ADDR_COUNT {2}' "$tcl"
grep -Fq 'set PSU__DDRC__BG_ADDR_COUNT {1}' "$tcl"

for size in 4 8; do
  printf -v board 'AUP-ZU3-%sGB' "$size"
  printf -v machine 'zynqmp-aup-zu3-%sgb' "$size"
  dest="$out/$board"
  mkdir -p "$dest/base" "$dest/edf_bsp"

  cat > "$dest/$board.spec" <<EOF
# PYNQ 4.0.0 port; no base PL overlay is installed until validated.
ARCH_$board := aarch64
FPGA_MANAGER_$board := 1
STAGE4_PACKAGES_$board := xrt pynq ethernet usbgadget
EOF

  cat > "$dest/edf.env" <<EOF
EDF_MANIFEST_TAG=amd-edf-rel-v25.11.1
EDF_MODE=custom
EDF_BOOT_MACHINE=$machine
EDF_LINUX_MACHINE=$machine
BSP_XSA_PATH=base/base.xsa
# Preserve the board kernel config path for the meta-pynq BitBake recipe.
export BB_ENV_PASSTHROUGH_ADDITIONS="\${BB_ENV_PASSTHROUGH_ADDITIONS:-} PYNQ_BOARD_KCFG"
EOF

  # The generic UIO platform driver binds the fabric interrupt node.
  cat > "$dest/edf_bsp/kernel.cfg" <<'EOF'
CONFIG_UIO=y
CONFIG_UIO_PDRV_GENIRQ=y
EOF

  # The PetaLinux-only system-conf.dtsi include is absent from EDF.
  # Inline Linux PHY binding constants because EDF does not expose their header to gcc.
  sed '/^[[:space:]]*\/include\/[[:space:]]*"system-conf.dtsi"[[:space:]]*$/d' "$dtsi" |
    sed -e 's|^#include <dt-bindings/phy/phy.h>$|// Linux PHY binding constants; see include/dt-bindings/phy/phy.h|' \
        -e 's/PHY_TYPE_DP/6/g' \
        -e 's/PHY_TYPE_USB3/4/g' > "$dest/edf_bsp/board.dtsi"

  cat > "$dest/DDR-CONFIG.txt" <<EOF
Memory variant: $size GB
Vendor source: $vendor_sha
Required XSA: base/base.xsa
Hardware initialization must be generated and verified for exactly $size GB.
Vendor TCL distinguishes 4 GB (DRAM_WIDTH=16 Bits, BG_ADDR_COUNT=1)
from 8 GB (DRAM_WIDTH=8 Bits, BG_ADDR_COUNT=2).
EDF_DDR_HIGH_BANK_REG requires checking against the generated 2025.2 SDT.
No XSA, BOOT.BIN, bitstream, kernel, or SD card image was generated.
EOF
done

echo "Prepared two unvalidated board definitions under $out"
echo "Required next: separate Vivado 2025.2 XSAs and DDR address-map review."
