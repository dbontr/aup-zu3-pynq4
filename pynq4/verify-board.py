#!/usr/bin/env python3
"""Run on a booted AUP-ZU3 using the PYNQ 4.0 virtual environment."""

import gzip
import grp
import importlib.metadata
import os
import stat
import subprocess
import sys
import warnings
from pathlib import Path

import numpy as np

if len(sys.argv) != 2 or sys.argv[1] not in {"4GB", "8GB"}:
    sys.exit("Usage: verify-board.py {4GB|8GB}")

variant = sys.argv[1]


def require(condition, message):
    if not condition:
        sys.exit("FAIL: " + message)
    print("PASS: " + message)


# Clock setup uses privileged MMIO. XRT metadata parsing uses xclbinutil.
require(os.geteuid() == 0, "root access for FPGA clock control")
service = subprocess.run(
    [
        "systemctl",
        "show",
        "clear_pl_statefile.service",
        "--no-pager",
        "-p",
        "Result",
        "-p",
        "ExecMainStatus",
        "-p",
        "ExecMainStartTimestampMonotonic",
    ],
    capture_output=True,
    text=True,
    check=False,
)
require(service.returncode == 0, "PL startup service status is available")
startup = dict(
    line.split("=", 1) for line in service.stdout.splitlines() if "=" in line
)
require(
    startup.get("Result") == "success"
    and startup.get("ExecMainStatus") == "0"
    and int(startup.get("ExecMainStartTimestampMonotonic", "0")) > 0,
    "PL state initialization completed on boot",
)
xrt = Path(os.environ.get("XILINX_XRT", "/opt/xilinx/xrt"))
require((xrt / "bin" / "xclbinutil").is_file(), "XRT metadata utility is installed")
os.environ["XILINX_XRT"] = str(xrt)
os.environ["PATH"] = str(xrt / "bin") + os.pathsep + os.environ.get("PATH", "")

config = Path("/proc/config.gz")
require(config.is_file(), "running Linux kernel configuration is available")
with gzip.open(config, "rt") as stream:
    kernel_options = {line.strip() for line in stream}
builtin_uio = "CONFIG_UIO_PDRV_GENIRQ=y" in kernel_options
loaded_uio = Path("/sys/module/uio_pdrv_genirq").is_dir()
require(
    "CONFIG_UIO=y" in kernel_options and (builtin_uio or loaded_uio),
    "generic UIO platform interrupt driver is built in or loaded",
)
fabric = next(Path("/sys/firmware/devicetree/base").glob("fabric@*"), None)
require(fabric is not None, "FPGA fabric interrupt node is in the device tree")
uio = Path("/sys/class/uio")
fabric_uio = [
    dev
    for dev in uio.glob("uio*")
    if (dev / "device/of_node").resolve() == fabric.resolve()
]
require(bool(fabric_uio), "FPGA fabric interrupt is registered with UIO")
require(
    any(fabric.name in line for line in Path("/proc/interrupts").read_text().splitlines()),
    "FPGA fabric interrupt is listed in /proc/interrupts",
)
device = Path("/dev") / fabric_uio[0].name
device_stat = device.stat()
require(
    grp.getgrgid(device_stat.st_gid).gr_name == "xilinx"
    and stat.S_IMODE(device_stat.st_mode) & 0o060 == 0o060,
    "xilinx group has read/write access to the fabric UIO device",
)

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
from pynq import allocate
from pynq.overlays import base as board_base

base = Path(board_base.__file__).resolve().parent / "base.bit"
BaseOverlay = board_base.BaseOverlay
require(base.is_file() and base.stat().st_size > 0, "base.bit is installed")
metadata = base.with_suffix(".hwh")
require(metadata.is_file() and metadata.stat().st_size > 0, "base.hwh is installed")

with warnings.catch_warnings(record=True) as overlay_warnings:
    warnings.simplefilter("always")
    overlay = BaseOverlay(str(base), download=True)
require(
    not any("Could not find UIO device" in str(w.message) for w in overlay_warnings),
    "all overlay interrupts have UIO devices",
)
require(overlay.is_loaded(), "AUP-ZU3 overlay programmed into the FPGA")
require(bool(overlay.ip_dict), "FPGA overlay metadata contains mapped IP")
require(hasattr(overlay, "leds") and hasattr(overlay, "buttons"), "AUP-ZU3 GPIO drivers initialized")
manager = Path("/sys/class/fpga_manager/fpga0/state")
if manager.is_file():
    require(manager.read_text().strip() == "operating", "FPGA manager is operating")

# Check that XRT can allocate and synchronize a physically addressed buffer.
# This does not substitute for a PL AXI DMA transfer test.

buffer = allocate(shape=(4096,), dtype=np.uint8)
try:
    buffer[:] = np.arange(4096, dtype=np.uint8)
    buffer.sync_to_device()
    require(buffer.device_address > 0, "XRT buffer allocation and synchronization")
finally:
    buffer.freebuffer()

print("HARDWARE_SMOKE_TEST=PASS")
