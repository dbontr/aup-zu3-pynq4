#!/usr/bin/env python3
"""Inspect a captured AUP-ZU3 UART boot log for Linux startup evidence.

This cannot establish the board's physical boot-switch position or power cycle.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re

ANSI_ESCAPE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
STAGES = {
    "fsbl": re.compile(r"(?:First Stage Boot Loader|FSBL Initialization)", re.I),
    "tf_a": re.compile(r"(?:NOTICE:\s*BL31|ARM Trusted Firmware)", re.I),
    "u_boot": re.compile(r"\bU-Boot\b", re.I),
    "linux_kernel": re.compile(r"\bLinux version\s+\d", re.I),
    "login_prompt": re.compile(r"(?m)^\s*[^\r\n]{0,80}\blogin:\s*$", re.I),
}
FATALS = {
    "kernel_panic": re.compile(r"Kernel panic\s*[-:]", re.I),
    "root_mount_failure": re.compile(r"(?:VFS: Unable to mount root fs|Cannot open root device)", re.I),
    "boot_image_failure": re.compile(r"(?:Wrong Image Format for bootm|Bad Linux ARM64 Image magic!)", re.I),
    "userspace_init_failure": re.compile(r"(?:Failed to execute /sbin/init|No working init found)", re.I),
}


def inspect(raw: bytes) -> dict[str, object]:
    text = ANSI_ESCAPE.sub("", raw.decode("utf-8", errors="replace")).replace("\r", "\n")
    matches = {name: pattern.search(text) for name, pattern in STAGES.items()}
    stages = {name: match is not None for name, match in matches.items()}
    errors = [name for name, pattern in FATALS.items() if pattern.search(text)]
    missing = [name for name, present in stages.items() if not present]
    positions = [match.start() for match in matches.values() if match is not None]
    stages_in_order = len(positions) == len(STAGES) and positions == sorted(positions)
    passed = not errors and not missing and stages_in_order
    return {
        "uart_sequence_passed": passed,
        "stages": stages,
        "missing_required_stages": missing,
        "stages_in_order": stages_in_order,
        "fatal_indicators": errors,
        "bytes_captured": len(raw),
        "physical_sd_boot_verified": False,
        "qualification": "UART output does not establish physical SD boot mode or independent cold boot",
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="UART recording from capture-boot.sh")
    parser.add_argument("--json", action="store_true", help="Print machine-readable findings")
    args = parser.parse_args()
    try:
        raw = args.log.read_bytes()
    except OSError as exc:
        parser.error(str(exc))
    result = inspect(raw)
    if args.json:
        print(json.dumps(result, indent=2, sort_keys=True))
    else:
        for name, detected in result["stages"].items():
            print(f"{'FOUND' if detected else 'MISSING'}: {name}")
        for name in result["fatal_indicators"]:
            print(f"FATAL: {name}")
        print("UART_BOOT_SEQUENCE=" + ("PASS" if result["uart_sequence_passed"] else "FAIL"))
        print("PHYSICAL_SD_BOOT=NOT_VERIFIED_BY_UART")
    return 0 if result["uart_sequence_passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
