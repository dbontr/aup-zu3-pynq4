#!/usr/bin/env bash
set -euo pipefail
[[ $# == 1 ]] || { echo 'Usage: import-image.sh INPUT.tar.gz' >&2; exit 2; }
archive=$(realpath -e -- "$1")
[[ "$archive" == *.tar.gz && -f "$archive" && ! -L "$1" ]] || exit 2
parent=$(dirname "$archive")
base=$(basename "$archive")
[[ -f "$archive.sha256" ]] || { echo 'Missing checksum manifest' >&2; exit 2; }
(cd "$parent" && sha256sum -c -- "$base.sha256")
gzip -dc -- "$archive" | docker load
