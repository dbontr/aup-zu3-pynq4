#!/usr/bin/env python3
"""Apply the reproducible AMD EDF sdt-artifacts Python-scope fix.

BitBake appends the recipe's Python perform_packagecopy body to a base
function that already references the global os module. An import of os in
the appended body makes that name local in the whole combined function,
raising UnboundLocalError before the appended code is reached.
"""
from __future__ import annotations

import argparse
from pathlib import Path


RECIPE = Path(
    "sources/meta-xilinx/meta-xilinx-standalone-sdt/"
    "recipes-bsp/sdt-artifacts/sdt-artifacts.bb"
)
START = "python perform_packagecopy() {"
STOP = "\n}"
OLD_CALL = "os.path.join(d.getVar('D'), '.')"
NEW_CALL = "__import__('os').path.join(d.getVar('D'), '.')"


def patch_recipe(path: Path) -> bool:
    source = path.read_text(encoding="utf-8")
    start = source.find(START)
    if start < 0 or source.find(START, start + len(START)) >= 0:
        raise ValueError(f"Expected one {START!r} block in {path}")
    end = source.find(STOP, start)
    if end < 0:
        raise ValueError(f"Unterminated {START!r} block in {path}")
    end += len(STOP)
    block = source[start:end]
    if (NEW_CALL in block or '__import__("os").path.join(d.getVar(\'D\'), \'.\')' in block) and "    import os\n" not in block:
        return False
    if block.count(OLD_CALL) != 1 or "    import os\n" not in block:
        raise ValueError(
            "Unexpected upstream sdt-artifacts recipe; review changes before patching"
        )
    changed = block.replace("    import os\n", "").replace(OLD_CALL, NEW_CALL)
    path.write_text(source[:start] + changed + source[end:], encoding="utf-8")
    return True


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "edf_root", type=Path, help="EDF checkout containing the sources/ directory"
    )
    args = parser.parse_args()
    path = args.edf_root.expanduser().resolve() / RECIPE
    if not path.is_file():
        parser.error(f"No EDF recipe at {path}")
    print(f"{'Patched' if patch_recipe(path) else 'Already patched'}: {path}")


if __name__ == "__main__":
    main()
