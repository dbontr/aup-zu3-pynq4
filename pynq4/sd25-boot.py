#!/usr/bin/env python3
"""Construct or verify a pinned AUP-ZU3 hybrid SD25 boot binary."""
import argparse
import hashlib
import os
from pathlib import Path

# The complete input digest binds the offset to the verified boot-stage DTB.
PINS = {
    "4GB": (
        "61fca4028a975bb82f1546ee15a1094fc1ec0d32860221941850245c56b8578d",
        "1ddecccdf591f0998d8cfcedb1a0926a24e531a3eb50e9c433d9a36958ac9828",
    ),
    "8GB": (
        "7071c3992b5d6e58eb624238fc04fbc1ac26485b1d601ad7aee4c6f028d2077a",
        "008c06b74fcf2cbd89704c29e199e8ad7dd6abe25a8ad8db9eed7cb48be28ae0",
    ),
}
OFFSET = 302012
OLD = (33333000).to_bytes(4, "big")
NEW = (25000000).to_bytes(4, "big")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def patch_frequency(data, expected_input, expected_output):
    if digest(data) != expected_input:
        raise ValueError("Hybrid boot firmware SHA-256 does not match")
    if data[OFFSET:OFFSET + 4] != OLD:
        raise ValueError("Unexpected boot-stage SD frequency")
    result = data[:OFFSET] + NEW + data[OFFSET + 4:]
    if digest(result) != expected_output:
        raise ValueError("SD25 boot firmware SHA-256 does not match")
    return result


def write_exclusive(path, data):
    # Do not overwrite existing firmware or leave incomplete output.
    with path.open("xb") as stream:
        try:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        except BaseException:
            path.unlink()
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("variant", choices=tuple(PINS))
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path, nargs="?")
    args = parser.parse_args()
    input_hash, output_hash = PINS[args.variant]
    try:
        data = args.input.read_bytes()
        if args.output is None:
            if digest(data) != output_hash or data[OFFSET:OFFSET + 4] != NEW:
                raise ValueError("Not the pinned SD25 boot firmware")
        else:
            data = patch_frequency(data, input_hash, output_hash)
            write_exclusive(args.output, data)
    except (OSError, ValueError) as exc:
        parser.exit(1, f"FAIL: {exc}\n")
    print(f"SD25_BOOT_SHA256={digest(data)}")


if __name__ == "__main__":
    main()
