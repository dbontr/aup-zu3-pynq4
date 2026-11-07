# AUP-ZU3 AXI DMA high-DDR loopback

The Vivado design implements a two-channel AXI DMA with **64-bit physical address support**, a 64-bit memory-mapped data path and a looped-back AXI4-Stream FIFO. It is an independent test overlay. It does not replace PYNQ's base peripheral overlay or modify the SD-card boot image.

## Hardware design

The source uses AMD's AUP-ZU3 processing-system configuration with variant-specific DDR parameters:

| Board | DRAM width | Bank-group address count |
| --- | --- | --- |
| 4 GiB | 16 Bits | 1 |
| 8 GiB | 8 Bits | 2 |

Both boards expose high DDR starting at physical address `0x800000000`, but their bank sizes differ. Never exchange FSBL or PS initialization binaries between memory configurations.

Prerequisites: authorized Vivado **2025.2**, AUP-ZU3 reference repository pinned at `4a12dc86e310c696c6466fd96bcb971f76b957c7`, and sufficient synthesis resources.

Invoke from the `pynq4/dma64/` directory:

```sh
vivado -mode batch -source build.tcl -tclargs 8 "$AUP_SOURCE" "$OUTPUT_DIR" validate
vivado -mode batch -source build.tcl -tclargs 8 "$AUP_SOURCE" "$OUTPUT_DIR" build
```

Use **separate empty output directories** for each command, and change `8` to `4` for the other module. The `validate` flow checks Vivado block-diagram connectivity, records the address map, and fails unless both AXI DMA masters have an upper-DDR address segment. The `build` flow implements the design and exports `.xsa`, `.bit`, and `.hwh` files.

The DMA uses `C_ADDR_WIDTH=64`, AXI4 memory traffic through `S_AXI_HP0_FPD`, control via `M_AXI_HPM0_FPD`, and AXI4-Stream loopback via a FIFO that preserves `TLAST`. Hardware creation has not been independently verified until Vivado completes these commands; do not treat source-level validation as a bitstream or a working boot image.

## Build an SD image with the matching hardware platform

The DMA design is not a bootable image. Build the PYNQ 4.0 EDF boot chain and
Linux filesystem from the matching XSA rather than copying existing boot files.

From the repository root, on an isolated EDA machine with an authorized
Vivado/Vitis 2025.2 installation:

```sh
bash scripts/prepare.sh
bash scripts/build-container.sh
mkdir -p build/aupzu3-8gb
vivado -mode batch -source pynq4/dma64/build.tcl \
  -tclargs 8 "$PWD/upstream/AUP-ZU3" "$PWD/build/aupzu3-8gb" build
install -m 0644 build/aupzu3-8gb/aupzu3_dma64_8gb.xsa \
  upstream/PYNQ/sdbuild/boards/AUP-ZU3-8GB/base/base.xsa

export XILINX_TOOLS=/absolute/path/to/installed/2025.2
export XILINXD_LICENSE_FILE=/absolute/path/to/authorized/license
ALLOW_PRIVILEGED_EDA=1 bash scripts/run-container.sh \
  bash -lc 'make BOARDS=AUP-ZU3-8GB REBUILD_PYNQ_SDIST=1 REBUILD_PYNQ_ROOTFS=1'
```

The upstream image builder places the image in `upstream/PYNQ/sdbuild/output/`
and its boot files under `output/boot/AUP-ZU3-8GB/`. Verify their presence
and signatures before flashing. Use the manufacturer's matching overlay files
with `pynq4/assemble-image.sh` if the base PYNQ overlay is required; the
DMA loopback bitstream remains a separate test overlay. Apply
`pynq4/configure-cma.sh` only to the **8 GiB** candidate after image
assembly. The original bootloader, device tree, kernel, and root filesystem
must come from the same validated hardware-platform build.

Repeat with `4`, an independent output directory, `AUP-ZU3-4GB`, and its
own `base/base.xsa` for the 4 GiB hardware. Do not reuse the 8 GiB FSBL,
DDR configuration, or 2 GiB high-CMA reservation on that module.

The repo's older `.img` and `BOOT.BIN` files have not established reliable
autonomous boot. Do not publish either variant until its physical boot gates
pass.

### Capture the first boot stage

Connect the board's programming UART to the designated Linux host, select SD
boot physically, and start the serial capture **before** applying board power:

```sh
bash pynq4/capture-boot.sh /dev/serial/by-id/YOUR_AUP_ZU3_UART \
  ./aupzu3-8gb-sd-coldboot.log 240
```

Replace the device path with the actual stable UART interface on the host.
Capture consecutive cold starts with JTAG disconnected. Determine the first
failing stage from the serial record before changing firmware or boot files.

## Physical acceptance

**SD boot first:** Set the board's physical boot selector to SD, install an image for the matching memory variant, power-cycle the board, and capture serial output beginning with FSBL and PMUFW. Check TF-A, U-Boot, Linux, DDR, PYNQ 4.0.0, and base-overlay programming without JTAG intervention. A checksum-correct image is not an accepted release.

On the booted board, place matching `.bit` and `.hwh` files together, then run:

```sh
/usr/local/share/pynq-venv/bin/python check.py aupzu3_dma64_8gb.bit --variant 8GB --require-high
```

The test enforces the board identity, DDR size, AXI DMA address width, and (for 8 GiB) at least 2 GiB CMA. It prints each buffer's physical address and requires both to lie above `0x800000000`. It checks a bounded 64 KiB loopback transfer, with deadline and byte-for-byte comparison. A successful test with low-DDR buffers does **not** certify high-address DMA. The 4 GiB module needs its own physical test.

### 2 GiB CMA on 8 GiB hardware

The existing `pynq4/configure-cma.sh` configures `cma=2048M@0x800000000-0x900000000` on the 8 GiB image. Confirm the request survived the boot chain with `cat /proc/cmdline` and `grep -E 'CmaTotal|CmaFree' /proc/meminfo`. CMA reservation does not guarantee that a PYNQ allocation comes from high DDR; the physical addresses in `check.py` are decisive. A 2 GiB pool does not imply a single 2 GiB DMA transaction.

Do not reserve all 2 GiB of a 4 GiB module's upper DDR bank without evaluating boot and normal memory use.

**Acceptance requires:** an autonomous SD cold boot, correct DDR discovery, working FPGA overlay, tested high-DDR AXI DMA transfers, and peripheral verification. Existing disk images and packaged archives are candidates, not proof of hardware compatibility.

See the repository `REFERENCES.md` for AMD and PYNQ primary documentation.
