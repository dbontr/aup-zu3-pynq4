# SD25 image and media qualification — 2026-12-05

## Reproducible inputs and outputs

Assembler/verifier source revision: `86c7eca661d6d5d4a97115e2418ef66000c226d9`. The four transferred scripts were compared with their exact Git blob identities and shell syntax was checked. Both retained unbooted V4 raw inputs passed their original SHA-256 manifest before assembly. These candidates are derived from those retained raw inputs, not from a running board and not from a new full upstream PYNQ source build.

| Candidate | Exact bytes | SHA-256 |
|---|---:|---|
| AUP-ZU3-4GB-PYNQ4-SD25.img | 8319401984 | `39dd792b9b29a776ce0bd2d2d9637b7bdbe73567f610db3190bccaed408308fe` |
| AUP-ZU3-8GB-PYNQ4-SD25.img | 10737418240 | `8b060ece622e0ea3220bc73fb020f64e340ac850da0645437597d138d8be3286` |

Both raw candidates passed STATIC_IMAGE_CHECK and STATIC_V4_IMAGE_CHECK. Bootgen -arch zynqmp -read completed for both original vendor and SD25 firmware variants. Independent extracted boot-stage device trees reported 25000000 Hz at /axi/mmc@ff160000 max-frequency. See SD25.md for the prior early-firmware comparison and three autonomous local boots; those boots were not performed with these newly assembled distribution candidates.

The 8 GB candidate passed an additional comparison against its source: identical bytes before the FAT boot partition and from the start of the root partition (109051904 bytes) to EOF, and an exact match of the extracted BOOT.BIN with the approved SD25 firmware. Compression, decompression digest verification, and the corresponding additional 4 GB audit were initiated; final completion has not yet been observed.

## Media qualification

The returned 16 GB nominal removable card reported 15931539456 bytes and its existing BOOT.BIN matched the previously qualified 8 GB SD25 firmware. A full raw recovery image was saved privately on the qualification host, SHA-256 recorded, and a second independent direct-I/O read compared against the entire backup. Result: RECOVERY_BACKUP_AND_SECOND_READ_PASS. The backup is read-only and is not a distribution artifact.

F3 and fio were not installed on the host. In their place, the qualification uses an independently generated 15931539456-byte random data file, a full-capacity buffered write with fsync, block-device buffer flush, and direct-I/O byte comparison against the reference file. The test is guarded by card identity, exact capacity, removable status, unmounted partitions, original BOOT.BIN match, verified backup, and an exclusive media lock. The random pattern and recovery backup both have recorded checksums. The destructive write was observed in progress; no full-capacity write/read pass is claimed yet. This test does not constitute F3 certification or prove long-term endurance.

## Release gates still outstanding

- Complete full-capacity write/readback and repeat direct comparison after physical reinsertion.
- Complete archive validation for both variants; decompress the actual 8 GB distribution archive and verify its raw SHA-256.
- Flash the qualified card using the pinned flash utility, compare the complete image via direct readback, remove/reinsert, and independently compare again before booting.
- Boot the actual pristine 8 GB distribution image without JTAG initialization or U-Boot intervention. Check first-boot expansion and per-device identities, then run repeatability and privileged runtime/hardware tests.
- Run DDR/high-memory, PL DMA/interrupt, peripherals, networking and sustained stress qualification; collect failures rather than assume functionality.
- Obtain independent 8 GB and 4 GB board results. The 4 GB candidate is static-qualified only, not physically tested.
- Investigate the reported external FSBL-stage failure with exact image identity and UART trace; SD25's locally reproduced U-Boot SD failure is a distinct failure stage.

No public release is approved by these intermediate results.
