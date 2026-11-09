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
- [PYNQ ZOCL build recipe](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/sdbuild/boot/meta-pynq/recipes-xrt/zocl/zocl_git.bb) — AMD/Xilinx. Used for: version-pinned out-of-tree ZOCL driver sourcing for PYNQ 4.0.0.\n