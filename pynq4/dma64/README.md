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
