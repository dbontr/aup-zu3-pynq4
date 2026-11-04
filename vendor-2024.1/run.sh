#!/usr/bin/env bash
set -euo pipefail

directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
image="${EDA_IMAGE:-local/aup-zu3-eda:2024.1}"

if [[ "${1:-}" == --build ]]; then
  exec docker build --network host \
    --build-arg EDA_UID="$(id -u)" --build-arg EDA_GID="$(id -g)" \
    --tag "$image" "$directory"
fi

vendor_root="${AMD_TOOL_DIR:-$HOME/eda-tools}"
vendor_mount="${AMD_TOOL_CONTAINER_ROOT:-/opt/amd}"
workspace="${EDA_WORKSPACE:-$HOME/eda-workspace}"
cache="${EDA_CACHE:-$HOME/eda-cache}"
home_state="${EDA_HOME_STATE:-$HOME/.local/share/aup-zu3-eda}"
installers="${EDA_INSTALLER_DIR:-$HOME/vendor-installers}"

case "$vendor_mount" in
  /*) ;;
  *) echo 'AMD_TOOL_CONTAINER_ROOT must be an absolute container path.' >&2; exit 2 ;;
esac
case "$vendor_mount" in
  /|*/../*|*/..) echo 'Unsafe AMD_TOOL_CONTAINER_ROOT.' >&2; exit 2 ;;
esac

mkdir -p "$vendor_root" "$workspace" "$cache" "$home_state"
args=(--rm --init --shm-size=4g
  --user "$(id -u):$(id -g)"
  --env "HOME=/home/eda"
  --env "AMD_EDA_ROOT=$vendor_mount"
  --env "LANG=en_US.UTF-8" --env "LC_ALL=en_US.UTF-8"
  --mount "type=bind,src=$vendor_root,dst=$vendor_mount"
  --mount "type=bind,src=$workspace,dst=/workspace"
  --mount "type=bind,src=$cache,dst=/cache"
  --mount "type=bind,src=$home_state,dst=/home/eda"
  --workdir /workspace)
if [[ -d "$installers" ]]; then
  args+=(--mount "type=bind,src=$installers,dst=/installers,readonly")
fi

case "${1:-}" in
  --check)
    shift
    exec docker run "${args[@]}" "$image" verify-env.sh base
    ;;
  --check-vendor)
    shift
    exec docker run "${args[@]}" "$image" verify-env.sh vendor
    ;;
  --install-petalinux)
    shift
    exec docker run "${args[@]}" -it "$image" install-petalinux.sh "${1:-}"
    ;;
esac

if [[ -t 0 && -t 1 ]]; then
  args+=(-it)
fi
if [[ "$#" -eq 0 ]]; then
  exec docker run "${args[@]}" "$image" bash -lc 'source /usr/local/bin/load-env.sh; exec bash -i'
fi
exec docker run "${args[@]}" "$image" bash -lc 'source /usr/local/bin/load-env.sh; "$@"' bash "$@"
