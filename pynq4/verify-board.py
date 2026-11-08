#!/usr/bin/env python3
"""Run on a booted AUP-ZU3 using the PYNQ 4.0 virtual environment."""

import importlib.metadata
import sys
from pathlib import Path

if len(sys.argv) != 2 or sys.argv[1] not in {"4GB", "8GB"}:
    sys.exit("Usage: verify-board.py {4GB|8GB}")

variant = sys.argv[1]


def require(condition, message):
    if not condition:
        sys.exit("FAIL: " + message)
    print("PASS: " + message)


chosen = Path("/proc/device-tree/chosen/pynq_board")
require(chosen.is_file(), "PYNQ board identifier is available")
identity = chosen.read_bytes().rstrip(b"\x00").decode("ascii")
require(identity == "AUP-ZU3-" + variant, "board identity matches " + variant)

kb = next(
    int(line.split()[1])
    for line in Path("/proc/meminfo").read_text().splitlines()
    if line.startswith("MemTotal:")
)
gib = kb / 1048576
expected = 4 if variant == "4GB" else 8
require(expected - 1 < gib <= expected + 0.2, "Linux DDR capacity: %.2f GiB" % gib)

version = importlib.metadata.version("pynq")
require(version == "4.0.0", "PYNQ release is 4.0.0")
from pynq.overlays.base import BaseOverlay

from inspect import getfile

# Locate the installed PYNQ overlay rather than a user-specific notebook path.
base = Path(getfile(BaseOverlay)).resolve().parent / "base.bit"
require(base.is_file() and base.stat().st_size > 0, "base.bit is installed")
metadata = base.with_suffix(".hwh")
require(metadata.is_file() and metadata.stat().st_size > 0, "base.hwh is installed")

overlay = BaseOverlay(str(base), download=True)
require(overlay.is_loaded(), "AUP-ZU3 overlay programmed into the FPGA")
require(bool(overlay.ip_dict), "FPGA overlay metadata contains mapped IP")
require(hasattr(overlay, "leds") and hasattr(overlay, "buttons"), "AUP-ZU3 GPIO drivers initialized")
manager = Path("/sys/class/fpga_manager/fpga0/state")
if manager.is_file():
    require(manager.read_text().strip() == "operating", "FPGA manager is operating")

print("HARDWARE_SMOKE_TEST=PASS")
