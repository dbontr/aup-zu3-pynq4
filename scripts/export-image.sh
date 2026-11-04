#!/usr/bin/env bash
set -euo pipefail
[[ $# == 1 ]] || { echo 'Usage: export-image.sh OUTPUT.tar.gz' >&2; exit 2; }
[[ ${ALLOW_IMAGE_EXPORT:-} == 1 ]] || { echo 'Review image contents and set ALLOW_IMAGE_EXPORT=1' >&2; exit 2; }
image=local/aup-zu3-pynq4:d90670c69f7b
out=$(realpath -m -- "$1")
[[ "$out" == *.tar.gz && ! -e "$out" && ! -L "$out" ]] || exit 2
docker image inspect "$image" >/dev/null
umask 077
tmp=$(mktemp "$(dirname "$out")/.eda-image.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
docker save "$image" | gzip -n > "$tmp"
mv -- "$tmp" "$out"
trap - EXIT
(cd "$(dirname "$out")" && sha256sum "$(basename "$out")" > "$(basename "$out").sha256")
echo "Image archive and checksum: $out"
