#!/usr/bin/env bash
set -euo pipefail

if (( $# != 1 )); then
  echo "Usage: prepare-yocto-host.sh <EDF-build-directory>" >&2
  exit 2
fi

for program in curl dpkg-deb sha256sum mktemp realpath; do
  command -v "$program" >/dev/null || { echo "Missing required program: $program" >&2; exit 2; }
done

[[ "$(uname -m)" == x86_64 ]] || {
  echo "This pinned tar package requires an x86_64 build host" >&2
  exit 2
}

build_dir=$(realpath -e -- "$1")
[[ -d "$build_dir" ]] || exit 2

# GNU tar 1.35 can invoke openat2() in a way that older Yocto Pseudo
# wrappers cannot track; use the security-maintained Ubuntu tar 1.34.
version=1.34
root="$build_dir/.host-tools/gnu-tar-$version"
tar_bin="$root/bin/tar"
sha256=9e7a93d96b2c3ed82aa5959933bec3e5082c264b0ae45e86ab450f83886faace
url="https://security.ubuntu.com/ubuntu/pool/main/t/tar/tar_1.34+dfsg-1ubuntu0.1.22.04.6_amd64.deb"

if [[ ! -x "$tar_bin" ]]; then
  archive=$(mktemp --tmpdir="$build_dir" tar-1.34.XXXXXXXX.deb)
  trap 'rm -f -- "$archive"' EXIT
  curl --fail --silent --show-error --location --retry 3 "$url" --output "$archive"
  printf '%s  %s\n' "$sha256" "$archive" | sha256sum --check --status || {
    echo "Pinned GNU tar package checksum mismatch" >&2
    exit 1
  }
  mkdir -p -- "$root"
  dpkg-deb --extract "$archive" "$root"
fi

[[ "$("$tar_bin" --version | head -n 1)" == "tar (GNU tar) $version" ]] || {
  echo "Pinned GNU tar executable is invalid" >&2
  exit 1
}

shopt -s nullglob
for hosttools in "$build_dir"/tmp/hosttools "$build_dir"/tmp-*/hosttools; do
  [[ -d "$hosttools" ]] || continue
  ln -sfn -- "$tar_bin" "$hosttools/tar"
done

# Capture this path and put it first in PATH before launching BitBake.
printf '%s\n' "$root/bin"
