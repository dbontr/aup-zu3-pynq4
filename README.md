# AUP-ZU3 development environments

Two independent, shareable build flows:

- `pynq4/`: PYNQ 4.0.0, EDF and Vivado/Vitis 2025.2. The Docker image uses an exact upstream PYNQ source revision.
- `vendor-2024.1/`: AUP-ZU3/PetaLinux 2024.1 on Ubuntu 22.04. See its own README and `run.sh`.

This repository contains no licensed AMD tools, account credentials, board disk images, or build caches. Source revisions are pinned, but upstream package downloads must also be frozen for byte-for-byte container reproducibility.

## PYNQ 4.0.0

Use an isolated Linux x86-64 EDA host with Docker, sufficient disk and authorized Vivado/Vitis 2025.2.

```sh
bash scripts/prepare.sh
bash scripts/build-container.sh
export XILINX_TOOLS=/path/to/Vivado-and-Vitis-2025.2
export XILINXD_LICENSE_FILE=/path/to/authorized/license
ALLOW_PRIVILEGED_EDA=1 bash scripts/run-container.sh bash
```

The container needs host networking and elevated mount privileges for the upstream root-filesystem build. Run it **only in an authorized isolated EDA guest**, never on a router or general-purpose Kubernetes host. Install AMD tools separately; do not bake them or their licenses into an image.

`prepare.sh` also creates the 4 GB and 8 GB PYNQ board definitions. Provide separate verified DDR-specific XSAs under the generated `base/` folders before invoking upstream `sdbuild` Make targets. Consult `pynq4/README.md` for image assembly, CMA configuration and offline checks.

## Validation and distribution

The recorded PYNQ 4.0 images were assembled and statically inspected; **physical boot, DDR stress and FPGA DMA have not been accepted**. The source manifest records their checksums but the large images are deliberately not committed. Use a release asset or artifact store for verified compressed images. `pynq4/IMAGE-MANIFEST.json` is an offline build provenance record, not a boot certification.

Run `bash -n` on the launch scripts, review the Dockerfile and mounts, build the image in the EDA guest, and verify the generated image before flashing any card. Preserve the official vendor image as fallback until physical tests pass.

Upstream: https://github.com/Xilinx/PYNQ and https://github.com/Xilinx/AUP-ZU3. See `REFERENCES.md` for the toolchain and build documentation.

## Export and reuse the development image

After building and reviewing the base image, export it as a checksum-verified Docker image archive:

```sh
ALLOW_IMAGE_EXPORT=1 bash scripts/export-image.sh /outside/git/aup-zu3-pynq4.tar.gz
bash scripts/import-image.sh /outside/git/aup-zu3-pynq4.tar.gz
```

The archive is an image export, not a running-container checkpoint. Host-mounted Vivado/Vitis tools, licenses, workspaces and caches are not included. Never publish an image modified to contain licensed software or credentials. Store large image archives outside Git history.
