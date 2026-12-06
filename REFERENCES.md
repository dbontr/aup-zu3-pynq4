# References

- [PYNQ v4.0.0 source](https://github.com/Xilinx/PYNQ/tree/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f)  AMD/Xilinx. Used for: pinned PYNQ 4.0 source and upstream SD-build Dockerfile.
- [AUP-ZU3 reference source](https://github.com/Xilinx/AUP-ZU3/tree/4a12dc86e310c696c6466fd96bcb971f76b957c7)  AMD/Xilinx. Used for: hardware source and variant-specific DDR settings.
- [PetaLinux 2024.1](https://docs.amd.com/r/2024.1-English/ug1144-petalinux-tools-reference-guide)  AMD. Used for: vendor installation prerequisites.
- [PYNQ image-builder procedure](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/sdbuild/README.md)  AMD/Xilinx. Used for: source-pinned container builds, EDF dependencies and root filesystem assembly.
- [Docker build](https://docs.docker.com/reference/cli/docker/buildx/build/)  Docker. Used for: creating portable development images.
- [Docker run](https://docs.docker.com/reference/cli/docker/container/run/)  Docker. Used for: isolated EDA guest mounts, privileges and runtime configuration.
- [Docker image save](https://docs.docker.com/reference/cli/docker/image/save/)  Docker. Used for: portable software-environment image archives.
- [Docker image load](https://docs.docker.com/reference/cli/docker/image/load/)  Docker. Used for: restoring verified image archives.
- [dosfstools fsck.fat manual](https://github.com/dosfstools/dosfstools/blob/master/manpages/fsck.fat.8.in) — dosfstools. Used for: non-writing FAT32 consistency verification of release images.
- [e2fsck manual](https://manpages.debian.org/testing/e2fsprogs/e2fsck.8.en.html) — e2fsprogs. Used for: forced non-writing ext4 consistency verification of release images.
- [GNU Coreutils: dd](https://www.gnu.org/software/coreutils/manual/html_node/dd-invocation.html) — GNU; Coreutils 9.11. Used for: synchronized SD writes, direct-I/O reads, exact byte-count readback and media qualification.
- [F3: Fight Flash Fraud](https://github.com/AltraMayor/f3/blob/master/doc/usage.rst) — F3 project. Used for: destructive SD-card capacity and authenticity qualification before image flashing.
- [AUP-ZU3 getting started](https://xilinx.github.io/AUP-ZU3/getting_started.html) — AMD/Xilinx. Used for: physical SD boot, power, and PYNQ startup acceptance procedures.
- [Zynq UltraScale+ boot modes](https://docs.amd.com/r/en-US/ug1085-zynq-ultrascale-trm/Boot-Modes) — AMD; UG1085 Rev 2.6. Used for: SD0 boot configuration and first-partition boot-image requirements.
- [systemd: Building Images Safely](https://systemd.io/BUILDING_IMAGES/) — systemd project. Used for: resetting per-machine identities in distributable SD images.
- [systemd machine-id](https://www.freedesktop.org/software/systemd/man/latest/machine-id.html) — systemd project. Used for: empty machine-ID initialization and D-Bus identity behavior on boot.
- [OpenSSH ssh-keygen(1)](https://man.openbsd.org/ssh-keygen.1) — OpenBSD. Used for: generating unique missing SSH host keys with `ssh-keygen -A` before starting sshd.
- [PYNQ ZOCL build recipe](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/sdbuild/boot/meta-pynq/recipes-xrt/zocl/zocl_git.bb) — AMD/Xilinx. Used for: version-pinned out-of-tree ZOCL driver sourcing for PYNQ 4.0.0.
- [PYNQ v4 kernel configuration](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/sdbuild/boot/meta-pynq/recipes-kernel/linux/linux-xlnx/pynq.cfg) — AMD/Xilinx. Used for: generic UIO platform interrupt-driver configuration.
- [Linux Userspace I/O HOWTO](https://docs.kernel.org/driver-api/uio-howto.html) — Linux kernel documentation. Used for: generic UIO platform-device and IRQ binding semantics.
- [Linux kernel embedded configuration extractor](https://github.com/torvalds/linux/blob/v6.12/scripts/extract-ikconfig) — Linux kernel. Used for: locating and decoding the IKCFG kernel configuration embedded in AArch64 Image artifacts.
- [modprobe.d(5)](https://man7.org/linux/man-pages/man5/modprobe.d.5.html) — kmod. Used for: module parameter configuration for `uio_pdrv_genirq`.
- [depmod(8)](https://man7.org/linux/man-pages/man8/depmod.8.html) — kmod. Used for: indexing installed AArch64 kernel modules in the SD root filesystem.
- [modules-load.d(5)](https://www.freedesktop.org/software/systemd/man/latest/modules-load.d.html) — systemd. Used for: deterministic generic UIO module loading during boot.
- [udev(7)](https://www.freedesktop.org/software/systemd/man/latest/udev.html) — systemd. Used for: assigning group access to dynamically created UIO devices.

- [AMD AXI DMA product guide PG021](https://docs.amd.com/r/en-US/pg021_axi_dma) — AMD. Used for: AXI DMA MM2S/S2MM loopback topology, control, and completion interrupts.
- [PYNQ 4.0 DMA driver](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/pynq/lib/dma.py) — AMD/Xilinx. Used for: PYNQ DMA transfer and interrupt-wait semantics.
- [Vivado Design Suite Tcl Command Reference UG835](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands) — AMD. Used for: IP Integrator graph generation, synthesis, implementation, and platform export.
- [Real Digital AUP-ZU3 4 GB PYNQ 3.1.1 boot archive](https://df5xthistukvx.cloudfront.net/AUP-ZU3-3.1.1-4GB-21Apr2026.tar.gz) — Real Digital; April 2026 V4 board package. Used for: variant-specific tested PS boot firmware and pinned boot-file digest.
- [Real Digital AUP-ZU3 8 GB PYNQ 3.1.1 boot archive](https://df5xthistukvx.cloudfront.net/AUP-ZU3-3.1.1-8GB-21Apr2026.tar.gz) — Real Digital; April 2026 V4 board package. Used for: variant-specific tested PS boot firmware and pinned boot-file digest.
- [U-Boot distro boot](https://docs.u-boot.org/en/v2024.01/develop/distro.html) — U-Boot; v2024.01. Used for: extlinux configuration discovery and boot method compatibility.

- [AMD Bootgen 2025.1 source](https://github.com/Xilinx/bootgen/tree/98a74ba333163fc3f3ac9614327c36ec61677444) — AMD/Xilinx. Used for: independent Zynq UltraScale+ boot-header and partition-table inspection and checksum validation.
- [Bootgen User Guide UG1283](https://docs.amd.com/r/en-US/ug1283-bootgen-user-guide) — AMD. Used for: ZynqMP boot-image structure, partition attributes, load addresses, and boot-header validation.
- [Zynq mkbootimage/exbootimage](https://github.com/antmicro/zynq-mkbootimage/tree/521a7b059b88a75bbce3a3481ae83385d8e71bc9) — Antmicro. Used for: independently extracting and comparing firmware payloads in reconstructed ZynqMP boot images.
- [MMC controller common properties](https://github.com/torvalds/linux/blob/v6.12/Documentation/devicetree/bindings/mmc/mmc-controller.yaml) — Linux kernel v6.12. Used for: SD bus max-frequency device-tree property semantics.
- [Zynq UltraScale+ MPSoC FSBL initialization source](https://github.com/Xilinx/embeddedsw/blob/xilinx_v2024.1/lib/sw_apps/zynqmp_fsbl/src/xfsbl_initialization.c) — AMD/Xilinx; 2024.1, blob `18a0d2a49594aee13a6977e1f0296a534f796b94`. Used for: FSBL banner ordering, boot-device validation, and initialization boundaries.
- [Zynq UltraScale+ FSBL diagnostic configuration](https://xilinx-wiki.atlassian.net/wiki/spaces/A/pages/18842019/Zynq+UltraScale+FSBL) — AMD. Used for: FSBL_DEBUG_INFO and FSBL_DEBUG_DETAILED diagnostic builds.
- [Real Digital AUP-ZU3 board](https://www.realdigital.org/hardware/aup-zu3) — Real Digital. Used for: V4 variant-specific PYNQ 3.1.1 reference images.

- [PYNQ resizefs package](https://github.com/Xilinx/PYNQ/tree/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/sdbuild/packages/resizefs) — AMD/Xilinx. Used for: first-boot service ownership, upstream expansion and swap initialization behavior.
- [cloud-utils growpart manual](https://github.com/canonical/cloud-utils/blob/main/man/growpart.1) — Canonical. Used for: growth thresholds and success, no-space and error exit status semantics.
- [util-linux partx manual](https://man7.org/linux/man-pages/man8/partx.8.html) — util-linux. Used for: updating kernel partition geometry after partition-table growth.
- [e2fsprogs resize2fs manual](https://man7.org/linux/man-pages/man8/resize2fs.8.html) — e2fsprogs. Used for: online ext4 expansion to the containing partition.
- [e2fsprogs dumpe2fs manual](https://man7.org/linux/man-pages/man8/dumpe2fs.8.html) — e2fsprogs. Used for: reading ext4 block count and block size to verify expansion.

- [e2fsprogs 1.47.4 debugfs source](https://github.com/tytso/e2fsprogs/tree/v1.47.4/debugfs) — e2fsprogs. Used for: offline ext4 file installation without mounting the filesystem read-write.
- [e2fsprogs 1.47.4 filesystem open implementation](https://github.com/tytso/e2fsprogs/blob/v1.47.4/lib/ext2fs/openfs.c) — e2fsprogs. Used for: deterministic metadata time via `SOURCE_DATE_EPOCH`.
- [util-linux 2.39.3 swapon manual](https://github.com/util-linux/util-linux/blob/v2.39.3/sys-utils/swapon.8.adoc) — util-linux. Used for: explicit --show=NAME active swap query on the target distribution.
