# References

- [PYNQ v4.0.0 source](https://github.com/Xilinx/PYNQ/tree/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f)  AMD/Xilinx. Used for: pinned PYNQ 4.0 source and upstream SD-build Dockerfile.
- [AUP-ZU3 reference source](https://github.com/Xilinx/AUP-ZU3/tree/4a12dc86e310c696c6466fd96bcb971f76b957c7)  AMD/Xilinx. Used for: hardware source and variant-specific DDR settings.
- [PetaLinux 2024.1](https://docs.amd.com/r/2024.1-English/ug1144-petalinux-tools-reference-guide)  AMD. Used for: vendor installation prerequisites.
- [PYNQ image-builder procedure](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/sdbuild/README.md)  AMD/Xilinx. Used for: source-pinned container builds, EDF dependencies and root filesystem assembly.
- [Docker build](https://docs.docker.com/reference/cli/docker/buildx/build/)  Docker. Used for: creating portable development images.
- [Docker run](https://docs.docker.com/reference/cli/docker/container/run/)  Docker. Used for: isolated EDA guest mounts, privileges and runtime configuration.
- [Docker image save](https://docs.docker.com/reference/cli/docker/image/save/)  Docker. Used for: portable software-environment image archives.
- [Docker image load](https://docs.docker.com/reference/cli/docker/image/load/)  Docker. Used for: restoring verified image archives.

- [Zynq UltraScale+ PL Masters](https://xilinx-wiki.atlassian.net/wiki/spaces/A/pages/18842169)  AMD Adaptive Computing Wiki. Used for: high-DDR access from programmable-logic AXI masters, high-address configuration, and reserved-memory requirements.
- [Zynq UltraScale+ MPSoC TRM: PS-PL interfaces](https://docs.amd.com/r/en-US/ug1085-zynq-ultrascale-trm/Functional-Description)  AMD UG1085. Used for: HP/HPC memory access and physical addressing capability.
- [PYNQ AXI DMA driver](https://github.com/Xilinx/PYNQ/blob/d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f/pynq/lib/dma.py)  AMD PYNQ v4.0.0. Used for: high-address DMA register writes, buffer rules, and transfer behavior.

- [Yocto bug 16143: Pseudo and tar openat2](https://bugzilla.yoctoproject.org/show_bug.cgi?id=16143)  Yocto Project. Used for: diagnosing untracked directory descriptors during EDF package creation.
- [Yocto Pseudo openat2 wrapper correction](https://patchwork.yoctoproject.org/project/yocto/patch/20260720-openat2-v1-1-e5f582efeba8@pbarker.dev/)  Yocto Project, July 2026. Used for: identifying the upstream ownership boundary for the EDF host-tool compatibility issue.
- [Ubuntu GNU tar 1.34 security package](https://packages.ubuntu.com/jammy/amd64/tar/download)  Canonical, July 2026. Used for: selecting and SHA-256-verifying the pinned build-host tar executable.
