# AUP-ZU3 PYNQ and development toolchains

PYNQ 4.0.0 SD-card images and reproducible assembly tools for the AUP-ZU3 4 GB and 8 GB boards, with separate PYNQ/EDF 2025.2 and vendor PetaLinux 2024.1 development environments.

## Download PYNQ 4.0.0

[Release candidate v4.0.0-rc.1](https://github.com/dbontr/aup-zu3-toolchains/releases/tag/v4.0.0-rc.1)

| Board | Image | Download size | Qualification |
| --- | --- | ---: | --- |
| 4 GB | [AUP-ZU3-4GB-PYNQ-4.0.0.img.xz](https://github.com/dbontr/aup-zu3-toolchains/releases/download/v4.0.0-rc.1/AUP-ZU3-4GB-PYNQ-4.0.0.img.xz) | 1.99 GiB | Offline verified; physical test pending |
| 8 GB | [AUP-ZU3-8GB-PYNQ-4.0.0.img.xz](https://github.com/dbontr/aup-zu3-toolchains/releases/download/v4.0.0-rc.1/AUP-ZU3-8GB-PYNQ-4.0.0.img.xz) | 1.98 GiB | Local first boot, FPGA/XRT and 5 GiB userspace DDR test passed |

Select the image for the board's DDR capacity. Both variants use the corrected first-boot initializer and pinned variant-specific firmware. The release is for engineering evaluation, not manufacturer certification or full production qualification. Independent board tests, DMA transfers, delivered fabric interrupts, repeat cold boots and endurance checks remain pending. See [qualification issue #2](https://github.com/dbontr/aup-zu3-toolchains/issues/2).

### Install

1. Download the matching archive, [SHA256SUMS](https://github.com/dbontr/aup-zu3-toolchains/releases/download/v4.0.0-rc.1/SHA256SUMS) and [RAW-SHA256SUMS](https://github.com/dbontr/aup-zu3-toolchains/releases/download/v4.0.0-rc.1/RAW-SHA256SUMS). Verify the selected archive's SHA-256 before extracting with XZ Utils or 7-Zip.
2. Verify the extracted raw image against its entry in RAW-SHA256SUMS. Use a genuine microSD card of at least 16 GB.
3. Flash the selected raw image and verify its full readback before boot. Follow the [flash and verification procedure](pynq4/README.md#byte-exact-sd-card-qualification). Flashing erases the selected card.
4. Set the board's boot switch to SD, connect the PROG UART at 115200 8N1, and power on. Allow the first-boot service to expand the root filesystem and initialize swap. See the [installation notes](https://github.com/dbontr/aup-zu3-toolchains/releases/download/v4.0.0-rc.1/README.txt).

The [qualification manifest](pynq4/qualification/SD25-MANIFEST.json) records exact image bytes, hashes, source revisions and hardware results. Its internal assembly filenames differ from the release filenames; their contents are identical. See [qualification evidence](pynq4/qualification/SD25-IMAGE.md) and [independent testing](pynq4/qualification/PORTABILITY.md).

## Build environments

- [PYNQ 4.0.0](pynq4/README.md): pinned PYNQ source, EDF, Vivado/Vitis 2025.2, board definitions, image assembly and verification.
- [Vendor PetaLinux 2024.1](vendor-2024.1/README.md): independent Ubuntu 22.04 environment for vendor tooling.

### Upstream source repositories

The source inputs are Git submodules pinned to the exact revisions recorded in [PROVENANCE.json](PROVENANCE.json):

| Submodule | Upstream source | Pinned commit |
| --- | --- | --- |
| [`upstream/AUP-ZU3`](upstream/AUP-ZU3) | [AMD/Xilinx AUP-ZU3](https://github.com/Xilinx/AUP-ZU3) | [`4a12dc8`](https://github.com/Xilinx/AUP-ZU3/commit/4a12dc86e310c696c6466fd96bcb971f76b957c7) |
| [`upstream/PYNQ`](upstream/PYNQ) | [AMD/Xilinx PYNQ 4.0.0](https://github.com/Xilinx/PYNQ) | [`d90670c`](https://github.com/Xilinx/PYNQ/commit/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f) |

After cloning this repository, initialize only the two direct submodules with `git submodule update --init --checkout -- upstream/AUP-ZU3 upstream/PYNQ`, or run `scripts/prepare.sh` to initialize them and generate the board definitions. The manufacturer's AUP-ZU3 repository contains its own older PYNQ submodule; that nested checkout is not the PYNQ 4.0.0 build input. The build uses `upstream/PYNQ` directly. Do not update the source pins without reviewing provenance and requalifying affected artifacts.

Use an isolated Linux x86-64 EDA guest with Docker, sufficient disk and authorized Vivado/Vitis 2025.2.

```sh
bash scripts/prepare.sh
bash scripts/build-container.sh
export XILINX_TOOLS=/path/to/Vivado-and-Vitis-2025.2
export XILINXD_LICENSE_FILE=/path/to/authorized/license
ALLOW_PRIVILEGED_EDA=1 bash scripts/run-container.sh bash
```

The container requires host networking and elevated mount privileges for the upstream root filesystem build. Run it only in an authorized isolated EDA guest, not on a router or shared host. Install licensed AMD tools separately; do not include tools or licenses in exported images. Provide the matching DDR-specific XSAs before invoking upstream SD-build targets.

Byte-identical assembly is verified from the retained pinned inputs on the qualified host. Full upstream source-build reproducibility is not verified. [Source provenance](PROVENANCE.json) and [references](REFERENCES.md) document the upstream revisions and technical sources.

### Export and reuse the development environment

```sh
ALLOW_IMAGE_EXPORT=1 bash scripts/export-image.sh /outside/git/aup-zu3-pynq4.tar.gz
bash scripts/import-image.sh /outside/git/aup-zu3-pynq4.tar.gz
```

The export is a Docker image archive, not a running-container checkpoint. Mounted tools, licenses, workspaces and caches are not included. Keep licensed software, credentials and large artifacts out of Git history. Distribute the SD images through GitHub Releases.
