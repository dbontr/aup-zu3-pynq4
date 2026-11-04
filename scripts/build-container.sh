#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
dockerfile="$root/upstream/PYNQ/sdbuild/Dockerfile"
[[ -f "$dockerfile" ]] || { echo 'Run scripts/prepare.sh first' >&2; exit 2; }
[[ $(git -C "$root/upstream/PYNQ" rev-parse HEAD) == d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f ]] || exit 1
image=local/aup-zu3-pynq4:d90670c69f7b
exec docker build --build-arg USERNAME="$(id -un)" --build-arg USER_UID="$(id -u)" --build-arg USER_GID="$(id -g)" -t "$image" "$root/upstream/PYNQ/sdbuild"
