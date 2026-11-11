#!/usr/bin/env python3
"""Qualify physical AXI DMA loopback and both DMA completion IRQs on AUP-ZU3.

Run as root under the installed PYNQ Python environment, with the matching
Vivado-generated .bit and .hwh in the same directory. Invoke through an
external timeout (for example, timeout 90s) so stalled transfers cannot hang
qualification indefinitely.
"""
import argparse
import time
from pathlib import Path

import numpy as np
from pynq import Overlay, allocate

def require(condition, message):
    if not condition:
        raise RuntimeError(message)
    print("PASS: " + message, flush=True)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("bitfile", type=Path)
    parser.add_argument("--bytes", type=int, default=65536)
    parser.add_argument("--iterations", type=int, default=4)
    args = parser.parse_args()
    require(args.bytes >= 4 and args.bytes % 4 == 0, "test length is 32-bit aligned")
    require(args.iterations >= 1, "iteration count is positive")
    require(args.bitfile.is_file(), "bitstream exists")
    require(args.bitfile.with_suffix(".hwh").is_file(), "matching hardware metadata exists")

    import os
    require(os.geteuid() == 0, "root access for FPGA programming")
    overlay = Overlay(str(args.bitfile), download=True)
    require(overlay.is_loaded(), "test bitstream programmed")
    require(hasattr(overlay, "axi_dma_0"), "AXI DMA exposed in hardware metadata")
    dma = overlay.axi_dma_0
    require(hasattr(dma, "sendchannel") and hasattr(dma, "recvchannel"),
            "simple-mode DMA exposes both channels")

    names = [str(k) for k in overlay.ip_dict]
    print("IP_INSTANCES=" + ",".join(names), flush=True)
    source = allocate(shape=(args.bytes,), dtype=np.uint8)
    destination = allocate(shape=(args.bytes,), dtype=np.uint8)
    try:
        for index in range(args.iterations):
            rng = np.random.default_rng(0xA0C0 + index)
            source[:] = rng.integers(0, 256, args.bytes, dtype=np.uint8)
            destination[:] = 0
            source.flush()
            destination.flush()
            # Arm S2MM first; otherwise short packets can be dropped.
            dma.recvchannel.transfer(destination)
            dma.sendchannel.transfer(source)
            dma.sendchannel.wait()
            dma.recvchannel.wait()
            destination.invalidate()
            require(np.array_equal(source, destination),
                    f"PL AXI DMA loopback data integrity, iteration {index + 1}")
        print("AXI_DMA_LOOPBACK=PASS", flush=True)
    finally:
        source.freebuffer()
        destination.freebuffer()

    # A DMA completion interrupt may be serviced by kernel/UIO or consumed by
    # the PYNQ interrupt controller. Verify the actual IRQ path separately;
    # a successful polling-mode transfer is not evidence of delivered IRQs.
    print("DMA_IRQ_DELIVERY=NOT_VERIFIED", flush=True)
    print("Hardware IRQ test requires registered interrupt path and event-count evidence.", flush=True)

if __name__ == "__main__":
    main()
