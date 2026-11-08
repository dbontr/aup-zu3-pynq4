#!/usr/bin/env python3
"""Exercise an AUP-ZU3 AXI DMA loopback with physical addresses above 4 GiB."""

import argparse
import importlib.metadata
from pathlib import Path
import signal
import sys
import time


def require(condition, detail):
    if not condition:
        raise RuntimeError(detail)
    print("PASS: " + detail, flush=True)


def integer_parameter(parameters, key):
    matches = [value for name, value in parameters.items() if name.lower() == key.lower()]
    if len(matches) != 1:
        raise RuntimeError(f"Missing or ambiguous overlay parameter: {key}")
    return int(matches[0], 0) if isinstance(matches[0], str) else int(matches[0])


def meminfo(name):
    prefix = name + ":"
    for line in Path("/proc/meminfo").read_text().splitlines():
        if line.startswith(prefix):
            return int(line.split()[1])
    raise RuntimeError(f"Memory statistic missing: {name}")


def in_high_ddr(buffer, variant):
    high_start = 0x800000000
    high_size = 0x180000000 if variant == "8GB" else 0x80000000
    start = buffer.physical_address
    return start >= high_start and start + buffer.nbytes <= high_start + high_size


def transfer(dma, source, destination, seconds):
    from numpy import array_equal

    dma.recvchannel.transfer(destination)
    dma.sendchannel.transfer(source)
    deadline = time.monotonic() + seconds
    while not (dma.sendchannel.idle and dma.recvchannel.idle):
        if dma.sendchannel.error or dma.recvchannel.error:
            raise RuntimeError("DMA reported an AXI error; inspect the high-DDR address map")
        if time.monotonic() >= deadline:
            raise TimeoutError("DMA did not complete within the deadline")
        time.sleep(0.005)
    dma.sendchannel.wait()
    dma.recvchannel.wait()
    destination.invalidate()
    require(array_equal(source, destination), "DMA data is unchanged after round trip")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bit", type=Path, help="Matching Vivado .bit; the .hwh must be alongside it")
    parser.add_argument("--variant", choices=("4GB", "8GB"), required=True)
    parser.add_argument("--words", type=int, default=16384, help="uint32 words per buffer (default 64 KiB)")
    parser.add_argument("--timeout", type=float, default=20.0)
    parser.add_argument("--require-high", action="store_true", help="Require buffers in high DDR")
    args = parser.parse_args()
    if not 1 <= args.words <= 1 << 19:
        parser.error("--words must be in [1, 524288] to bound each transfer")
    if not 1 <= args.timeout <= 120:
        parser.error("--timeout must be in [1, 120]")
    if not args.bit.is_file() or not args.bit.with_suffix(".hwh").is_file():
        parser.error("the .bit and matching .hwh files must both exist")
    require(importlib.metadata.version("pynq") == "4.0.0", "PYNQ 4.0.0 installed")

    chosen = Path("/proc/device-tree/chosen/pynq_board")
    identity = chosen.read_bytes().rstrip(b"\0").decode() if chosen.is_file() else ""
    require(identity == "AUP-ZU3-" + args.variant, "Matching physical board configuration")
    memory_kib = meminfo("MemTotal")
    expected_kib = (4 if args.variant == "4GB" else 8) * 1048576
    require(expected_kib - 1048576 < memory_kib <= expected_kib + 209715,
            "Correct Linux DDR capacity")
    if args.variant == "8GB":
        require(meminfo("CmaTotal") >= 2 * 1048576, "At least 2 GiB of CMA reserved")

    from pynq import Overlay, allocate
    import numpy as np

    def timed_out(signum, frame):
        raise TimeoutError("DMA driver exceeded its hard deadline")

    # Covers overlay initialization as well as the transfer path.
    signal.signal(signal.SIGALRM, timed_out)
    signal.alarm(int(args.timeout) + 30)
    overlay = Overlay(str(args.bit), download=True)
    require("axi_dma_0" in overlay.ip_dict, "AXI DMA present in PL metadata")
    params = overlay.ip_dict["axi_dma_0"].get("parameters", {})
    require(integer_parameter(params, "C_ADDR_WIDTH") == 64,
            "AXI DMA has 64-bit memory addresses")
    dma = overlay.axi_dma_0

    with allocate(shape=(args.words,), dtype=np.uint32) as source, \
         allocate(shape=(args.words,), dtype=np.uint32) as destination:
        print(f"TX_PHYS=0x{source.physical_address:016x}", flush=True)
        print(f"RX_PHYS=0x{destination.physical_address:016x}", flush=True)
        high = all(in_high_ddr(b, args.variant) for b in (source, destination))
        if args.require_high:
            require(high, "Both DMA buffers physically reside in high DDR")
        else:
            print("HIGH_DDR=" + ("YES" if high else "NO"), flush=True)
        source[:] = np.arange(args.words, dtype=np.uint32) ^ np.uint32(0xA5C3E179)
        destination[:] = 0
        signal.alarm(int(args.timeout) + 10)
        try:
            transfer(dma, source, destination, args.timeout)
        finally:
            signal.alarm(0)
    print("DMA64_LOOPBACK_PASS=" + ("HIGH_DDR" if high else "LOW_DDR"), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, TimeoutError, FileNotFoundError, ValueError) as exc:
        print(f"DMA64_LOOPBACK_FAIL: {exc}", file=sys.stderr, flush=True)
        sys.exit(1)
