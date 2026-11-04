#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
mkdir -p "$root/upstream"
fetch() {
  local name=$1 url=$2 sha=$3 dir="$root/upstream/$1"
  if [[ ! -d "$dir/.git" ]]; then git clone --filter=blob:none "$url" "$dir"; fi
  git -C "$dir" fetch --quiet origin "$sha"
  git -C "$dir" checkout --quiet --detach "$sha"
  [[ $(git -C "$dir" rev-parse HEAD) == "$sha" ]]
}
fetch PYNQ https://github.com/Xilinx/PYNQ.git d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f
fetch AUP-ZU3 https://github.com/Xilinx/AUP-ZU3.git 4a12dc86e310c696c6466fd96bcb971f76b957c7
bash "$root/pynq4/prepare-boards.sh" "$root/upstream/PYNQ" "$root/upstream/AUP-ZU3" "$root/upstream/PYNQ/sdbuild/boards"
