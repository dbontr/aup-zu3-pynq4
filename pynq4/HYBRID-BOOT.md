# AUP-ZU3 hybrid boot firmware

The hybrid Zynq UltraScale+ MPSoC boot image retains the Real Digital AUP-ZU3 firmware stages that initialize a particular board revision and substitutes the matching PYNQ 4.0 U-Boot payload. Build separate images for the 8 GB and 4 GB board variants.

## Inputs and provenance

- Manufacturer `BOOT.BIN`: use the firmware supplied for the corresponding board and DDR variant. The image supplies the FSBL, PMU firmware, Arm Trusted Firmware, and boot-stage device tree.
- PYNQ 4.0 `BOOT.BIN`: use the same board variant's EDF 2025.2 boot package with U-Boot 2025.01. Its U-Boot payload supplies the replacement.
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

## SD25 compatibility profile

On the local 8 GB board, the hybrid boot firmware initializes U-Boot 2025.01.
At the 33,333,000 Hz SD bus rate, multi-block reads fail. Selecting MMC
legacy mode at 25 MHz permits the same card to load the kernel and reach
Linux. This is evidence of a clock/mode-dependent failure, not proof that
the frequency limit alone fixes every card or board revision.

The vendor boot-stage DTB contains `/axi/mmc@ff160000/max-frequency`.
For the exact hybrid binaries below, the big-endian cell is at byte
302012 (DTB starts at byte 284352; cell offset 17660). The patch changes
the cell from 33,333,000 Hz to 25,000,000 Hz. Only three bytes differ.
The whole-file SHA-256 checks bind the offset to the exact input and output;
do not apply this offset to arbitrary boot firmware.

| Variant | Hybrid BOOT.BIN SHA-256 | SD25 BOOT.BIN SHA-256 |
| --- | --- | --- |
| 4 GB | `61fca4028a975bb82f1546ee15a1094fc1ec0d32860221941850245c56b8578d` | `1ddecccdf591f0998d8cfcedb1a0926a24e531a3eb50e9c433d9a36958ac9828` |
| 8 GB | `7071c3992b5d6e58eb624238fc04fbc1ac26485b1d601ad7aee4c6f028d2077a` | `008c06b74fcf2cbd89704c29e199e8ad7dd6abe25a8ad8db9eed7cb48be28ae0` |

From the repository root, after constructing the variant-specific hybrid
firmware using the earlier procedure:

```sh
python3 pynq4/sd25-boot.py 8GB hybrid-8gb.BIN sd25-8gb.BIN
python3 pynq4/sd25-boot.py 4GB hybrid-4gb.BIN sd25-4gb.BIN
python3 pynq4/test-sd25-boot.py

sudo bash pynq4/prepare-v4-image.sh 8GB pynq4-8gb.img sd25-8gb.BIN AUP-ZU3-8GB-PYNQ4-SD25.img sd25
sudo bash pynq4/prepare-v4-image.sh 4GB pynq4-4gb.img sd25-4gb.BIN AUP-ZU3-4GB-PYNQ4-SD25.img sd25
```

Use the corresponding fully assembled, static-verified PYNQ 4 raw image
as input. Record its digest before assembly. The output includes the
corrected boot firmware; neither source image nor its root filesystem is
modified. The image tool runs the complete read-only static verification
gate and prints the raw image digest. Compress and independently verify the
archive and SD media according to the procedure in README.md.

Run Bootgen `-arch zynqmp -read` on each SD25 binary and independently
extract its payloads with exbootimage. Use
`fdtget -t u system.dtb /axi/mmc@ff160000 max-frequency` on the extracted
boot-stage DTB and require 25000000. Compare its other bytes, FSBL, PMU
firmware, TF-A, and U-Boot against the corresponding hybrid inputs.

A 25 MHz manual boot does not qualify SD25 firmware. Require autonomous
boot with no console intervention, SD mode and full UART capture,
PYNQ runtime tests, and three independently power-cycled boots on the
8 GB board. Mark the 4 GB image hardware-untested until a matching board
is available. The original manufacturer and EDF images remain fallback
and experimental control inputs.
