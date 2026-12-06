#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# Initialize the two direct, pinned inputs only. The vendor board's nested
# PYNQ submodule is a different revision and is not used by this build.
git -C "$root" -c submodule.recurse=false submodule update --init --checkout -- upstream/PYNQ upstream/AUP-ZU3
[[ $(git -C "$root/upstream/PYNQ" rev-parse HEAD) == d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f ]] || { echo 'Unexpected PYNQ revision; check the source pin.' >&2; exit 1; }
[[ $(git -C "$root/upstream/AUP-ZU3" rev-parse HEAD) == 4a12dc86e310c696c6466fd96bcb971f76b957c7 ]] || { echo 'Unexpected AUP-ZU3 revision; check the source pin.' >&2; exit 1; }
bash "$root/pynq4/prepare-boards.sh" "$root/upstream/PYNQ" "$root/upstream/AUP-ZU3" "$root/upstream/PYNQ/sdbuild/boards"
