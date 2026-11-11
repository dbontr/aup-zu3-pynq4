# AXI DMA and fabric-interrupt qualification

This is a separate programmable-logic test overlay. It is **not** part of the boot SD image, nor a replacement for the manufacturer base overlay. Its purpose is to distinguish successful DMA buffer allocation from a real memory-to-stream-to-memory transaction.

The design uses the AUP-ZU3 vendor processing-system configuration for the selected DDR variant. AXI DMA MM2S feeds AXI DMA S2MM through an AXI4-Stream register slice. PS high-performance DDR access is separate from the AXI-Lite control port. Both DMA completion interrupt pins connect to the PS fabric interrupt input.

## Build

Use AMD Vivado 2024.1 and the upstream Xilinx/AUP-ZU3 checkout pinned to the revision in the repository references.

```sh
vivado -mode batch -source pynq4/qualification/dma-irq/build.tcl \
  -tclargs /path/to/AUP-ZU3 8 /path/to/output
```

The expected products are `dma_irq_qualification.bit`, `dma_irq_qualification.hwh`, and an XSA. The Tcl build **has not yet been executed against licensed Vivado**; address connectivity, IP properties, timing, hardware export, and the XSA must be checked before using the output. Preserve the stock `base.bit` and `base.hwh`.

## Board test

Copy only the test BIT and matching HWH to a temporary directory on the running board. Run under the installed PYNQ 4.0 Python interpreter and with authorization for FPGA programming:

```sh
sudo timeout 90 /usr/local/share/pynq-venv/bin/python \
  verify-loopback.py /tmp/dma-qualification/dma_irq_qualification.bit \
  --bytes 65536 --iterations 4
```

This temporary test reprograms the PL and therefore temporarily replaces the running overlay; it does not modify SD boot firmware or the original image. Reprogram the stock base overlay afterward.

**Acceptance evidence:** `AXI_DMA_LOOPBACK=PASS` requires real memory-MM2S-stream-S2MM-memory transfers and byte equality. `DMA_IRQ_DELIVERY` remains `NOT_VERIFIED` until separately exercised via the intended board kernel/PYNQ interrupt path and recorded with observed events. A successful polling DMA test, a registered UIO device, or the presence of interrupt pins alone must not be reported as interrupt delivery.

Keep the original UART logs and image digests separate from experimental-overlay evidence. Do not publish either DDR image as fully hardware-qualified on the strength of this software alone. The 4 GB variant requires its own physical acceptance.
