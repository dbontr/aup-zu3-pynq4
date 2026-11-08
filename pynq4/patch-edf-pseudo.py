#!/usr/bin/env python3
"""Pin the PYNQ 4 EDF Pseudo recipe to the openat2-aware upstream revision."""

import os
from pathlib import Path
import stat
import sys
import tempfile

OLD_REVISION = "28dcefb809ce95db997811b5662f0b893b9923e0"
NEW_REVISION = "ca47829825f297d7bf83665c0541a9de4aa78009"
OLD_VERSION = 'PV = "1.9.0+git"'
NEW_VERSION = 'PV = "1.9.8+git"'
OBSOLETE_PATCHES = (
    "file://0001-configure-Prune-PIE-flags.patch",
    "file://older-glibc-symbols.patch",
)


def patch_recipe(recipe_path: Path) -> bool:
    content = recipe_path.read_text(encoding="utf-8")
    old_revision = f'SRCREV = "{OLD_REVISION}"'
    new_revision = f'SRCREV = "{NEW_REVISION}"'

    if new_revision in content and NEW_VERSION in content:
        if any(name in content for name in OBSOLETE_PATCHES):
            raise ValueError("Updated Pseudo recipe retains incompatible patches")
        return False

    if (
        content.count(old_revision) != 1
        or content.count(OLD_VERSION) != 1
        or content.count(OBSOLETE_PATCHES[0]) != 1
        or content.count(OBSOLETE_PATCHES[1]) != 2
    ):
        raise ValueError("EDF Pseudo recipe does not match the supported source revision")

    lines = []
    for line in content.splitlines(keepends=True):
        if OBSOLETE_PATCHES[0] in line:
            continue
        lines.append(line.replace(OBSOLETE_PATCHES[1], ""))

    modified = "".join(lines)
    modified = modified.replace(old_revision, new_revision).replace(
        OLD_VERSION, NEW_VERSION
    )
    original_mode = stat.S_IMODE(recipe_path.stat().st_mode)

    # Replace atomically so an interrupted edit cannot leave a partial recipe.
    descriptor, temporary = tempfile.mkstemp(
        prefix=".pseudo-recipe-", dir=recipe_path.parent
    )
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as output:
            output.write(modified)
        os.chmod(temporary, original_mode)
        os.replace(temporary, recipe_path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    return True


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: patch-edf-pseudo.py <path-to-pseudo_git.bb>", file=sys.stderr)
        return 2

    recipe = Path(sys.argv[1]).resolve(strict=True)
    if not recipe.is_file() or recipe.name != "pseudo_git.bb":
        print("Expected the EDF pseudo_git.bb recipe", file=sys.stderr)
        return 2

    try:
        changed = patch_recipe(recipe)
    except (OSError, ValueError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1

    print("Pseudo recipe pinned to 1.9.8" if changed else "Pseudo recipe already pinned")
    return 0


if __name__ == "__main__":
    sys.exit(main())
