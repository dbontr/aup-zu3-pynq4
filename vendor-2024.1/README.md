# AUP-ZU3 development environment (2024.1)

Reproducible Ubuntu 22.04 user space for the [AUP-ZU3 reference workflow](https://github.com/Xilinx/AUP-ZU3). This container supplies host build dependencies. It intentionally contains **no AMD software, account tokens, research projects, or board images**. Vivado, Vitis, and PetaLinux 2024.1 must be obtained and installed separately by an authorized user.

## Reproduce on a Linux x86-64 development machine

Install Docker, then run these commands in this directory:

```sh
./run.sh --build
./run.sh --check
./run.sh
```

The container uses Ubuntu 22.04, a Bash `/bin/sh`, `en_US.UTF-8`, and the packages required for AMD PetaLinux development. It provides passwordless sudo **inside the container**, rather than on the NixOS router or the physical host. The launcher mounts no Docker socket or Kubernetes credentials.

An unattended command is also possible:

```sh
./run.sh bash -lc 'command -v gcc && command -v python3'
```

The following host paths are configurable. The default directories are created when needed.

| Variable | Default on the Linux host | Container path |
| --- | --- | --- |
| `AMD_TOOL_DIR` | `~/eda-tools` | `AMD_TOOL_CONTAINER_ROOT` (default `/opt/amd`) |
| `EDA_WORKSPACE` | `~/eda-workspace` | `/workspace` |
| `EDA_CACHE` | `~/eda-cache` | `/cache` |
| `EDA_HOME_STATE` | `~/.local/share/aup-zu3-eda` | `/home/eda` |
| `EDA_INSTALLER_DIR` | `~/vendor-installers` | `/installers`, read-only |

The base check succeeds without proprietary tools. The strict check requires all three AMD vendor products at version 2024.1:

```sh
./run.sh --check-vendor
```

### Existing AMD tool installations

Installed AMD tools can retain absolute paths and must not be moved arbitrarily. The isolated EDA guest uses this form to access AMD tools installed at their original host paths:

```sh
AMD_TOOL_DIR="$HOME/eda-tools" \
AMD_TOOL_CONTAINER_ROOT="$HOME/eda-tools" \
./run.sh --check-vendor
```

The strict check reports Vivado, Vitis, and PetaLinux independently. Install Vitis 2024.1 using the authorized AMD Unified Installer, selecting the Vitis component within the existing 2024.1 tool installation. The container does not duplicate vendor binaries.

### Install PetaLinux 2024.1

Get the official `petalinux-v2024.1-05202009-installer.run` from the [AMD download archive](https://www.xilinx.com/support/download/index.html/content/xilinx/en/downloadNav/embedded-design-tools/archive.html), using your own AMD account and accepting the applicable vendor agreements. Verify the downloaded file's checksum against its authoritative source. Save the installer under `EDA_INSTALLER_DIR`, without committing it to Git.

Run the installer from an interactive terminal:

```sh
./run.sh --install-petalinux /installers/petalinux-v2024.1-05202009-installer.run
./run.sh --check-vendor
```

The script installs the AArch64 eSDK, which supports the XCZU3EG. It does not skip the AMD license prompts, and it refuses to run as root.

**Important:** PetaLinux embeds its installation directory into the Yocto eSDK. Keep `AMD_TOOL_CONTAINER_ROOT` at the same **internal** path for installation and later execution; do not move or copy an installed tool directory to another internal path.

### PYNQ 3.1 board-image builds

The reference [PYNQ 3.1 SD-image builder](https://github.com/Xilinx/PYNQ/tree/3c8b05fe5e46a6fb92613290c403734f97437ce5/sdbuild) requires additional build tools, including QEMU 5.2.0 and crosstool-ng, beyond the dependency-only image supplied here. Its Dockerfile installs these tools. The upstream image-building procedure requires container mount privileges; use its build container only inside an authorized, isolated EDA guest, not on the router or primary cluster host.

Check all three AMD tools before running the source builds:

```sh
./run.sh --check-vendor
```

Obtain the [AUP-ZU3 source repository](https://github.com/Xilinx/AUP-ZU3) and its exact PYNQ submodule. The root Makefile downloads the board-independent PYNQ 3.1 source distribution and AArch64 Ubuntu root filesystem. Run the upstream `pynq/sdbuild` environment check inside the intended build environment, then build each memory configuration in a **separate clean checkout**:

```sh
# In a prepared AUP-ZU3 checkout for the 4 GB board:
make image-4gb

# In a separate prepared AUP-ZU3 checkout for the 8 GB board:
make image-8gb
```

Separate checkouts prevent reuse of the DDR-specific `base/base.bit` build artifact and avoid overwriting the common `sdbuild/output/AUP-ZU3-3.1.img` output path. Verify each resulting disk image and its FAT boot partition before flashing and testing on its matching physical board. The two targets produce **PYNQ 3.1**, not PYNQ 4.0.

### Sharing

The Dockerfile, launcher, and checks can be shared independently of vendor licenses. After a successful local build, the **clean dependency-only image** can be exported:

```sh
docker save local/aup-zu3-eda:2024.1 | gzip > aup-zu3-eda-2024.1.tar.gz
```

The recipient runs `docker load -i aup-zu3-eda-2024.1.tar.gz` and then uses `run.sh`. For different host UID/GID values, rebuilding from the Dockerfile is preferred. Recipients must obtain their own AMD tools and check entitlement; never include vendor binaries, account credentials, or licensed data in the exported image.

### Resource constraints

[AMD UG1144](https://docs.amd.com/r/2024.1-English/ug1144-petalinux-tools-reference-guide/Installation-Requirements) recommends **100 GB free storage, at least 8 GB RAM, and eight CPU cores** for PetaLinux development. That capacity is in addition to Vivado installation and future build outputs. The container cannot create physical resources that the host VM lacks.

The official [AUP-ZU3 repository](https://github.com/Xilinx/AUP-ZU3) describes separate 4 GB and 8 GB board-image targets. **Neither target is run by this environment.** Some later vendor build stages need additional trusted-VM privileges or nested container operations; review and enable those only for an authorized build job, not in this dependency image.

## Technical references

- [AUP-ZU3 reference repository](https://github.com/Xilinx/AUP-ZU3) — vendor build prerequisites.
- [PetaLinux 2024.1 UG1144 installation requirements](https://docs.amd.com/r/2024.1-English/ug1144-petalinux-tools-reference-guide/Installation-Requirements) — operating system, storage, and shell requirements.
- [PetaLinux 2024.1 UG1144 installation steps](https://docs.amd.com/r/2024.1-English/ug1144-petalinux-tools-reference-guide/Installing-the-PetaLinux-Tool) — installer flags and installation-path restriction.
- [Yocto build host prerequisites](https://docs.yoctoproject.org/ref-manual/system-requirements.html) — host package selection.
