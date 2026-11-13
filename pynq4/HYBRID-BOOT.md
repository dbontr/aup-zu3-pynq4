# AUP-ZU3 hybrid boot firmware

The hybrid Zynq UltraScale+ MPSoC boot image retains the Real Digital AUP-ZU3 firmware stages that initialize a particular board revision and substitutes the matching PYNQ 4.0 U-Boot payload. Build separate images for the 8 GB and 4 GB board variants.

## Inputs and provenance

- Manufacturer `BOOT.BIN`: use the firmware supplied for the corresponding board and DDR variant. The image supplies the FSBL, PMU firmware, Arm Trusted Firmware, and boot-stage device tree.
- PYNQ 4.0 `BOOT.BIN`: use the same board variant's EDF 2025.01 boot package. Its U-Boot payload supplies the replacement.
- For each binary, record an independently obtained SHA-256 checksum.

The source inputs must be unencrypted and unauthenticated. This procedure does not sign or encrypt the result. Do not use it for secure-boot images.

## Build

Run with Go 1.22 or newer:

```sh
go run ./pynq4/hybrid-boot.go \
  -vendor path/to/manufacturer-BOOT.BIN \
  -vendor-sha256 MANUFACTURER_SHA256 \
  -control path/to/pynq4-BOOT.BIN \
  -control-sha256 PYNQ_SHA256 \
  -output path/to/hybrid-BOOT.BIN
```

The builder requires exactly one A53-0, EL2 U-Boot partition in each source. That partition must be the final, unsigned, unencrypted partition with load and execution address `0x08000000`. The builder validates the partition-header chain, length fields, input digests, and header checksums. It preserves every manufacturer byte before the original U-Boot payload except the final partition's three size fields and its checksum. It appends the control U-Boot payload without changing other partitions. It never overwrites an existing output.

## Independent verification

Use AMD Bootgen to read the reconstructed firmware, then independently extract all partitions and compare them against the source inputs:

```sh
bootgen -arch zynqmp -read path/to/hybrid-BOOT.BIN
exbootimage -ux path/to/hybrid-BOOT.BIN
```

The manufacturer FSBL, Trusted Firmware, and boot-stage device tree must match exactly. The U-Boot payload must match the corresponding PYNQ 4.0 source. Both header parsing and payload comparison must succeed.

To prepare a flashable SD image, copy the correct PYNQ 4.0 raw disk image, replace only `BOOT.BIN` inside its existing FAT32 boot partition, and verify the replacement by readback. Preserve the source raw image unchanged.

## Hardware qualification

Firmware construction and static readback do **not** establish boot reliability. Before distributing either variant, validate the complete **flash, SD boot, unattended Linux initialization, PYNQ 4.0, Jupyter, and FPGA overlay** sequence on the actual target board. Record at least three independent cold boots for the 8 GB image. Repeat an independent qualification on a physical 4 GB board; an 8 GB boot cannot qualify the 4 GB variant. Test additional Real Digital hardware revisions before claiming broad compatibility.

Specifically inspect U-Boot MMC partition discovery and multi-block reads for the previously observed `mmc fail to send stop cmd` failure. A candidate that requires an interactive U-Boot rescan or boot command does not pass.

## References

See the repository's root `REFERENCES.md` for the pinned manufacturer hardware source, Real Digital variant-specific boot archives, AMD Bootgen 2025.1, UG1283, and the independent ZynqMP partition extractor.
