# SD25 image and media qualification — 2026-12-05

## Initial candidates (historical; superseded by corrected images below)

Assembler/verifier source revision: `86c7eca661d6d5d4a97115e2418ef66000c226d9`. The four transferred scripts were compared with their exact Git blob identities and shell syntax was checked. Both retained unbooted V4 raw inputs passed their original SHA-256 manifest before assembly. These candidates are derived from those retained raw inputs, not from a running board and not from a new full upstream PYNQ source build.

| Candidate | Exact bytes | SHA-256 |
|---|---:|---|
| AUP-ZU3-4GB-PYNQ4-SD25.img | 8319401984 | `39dd792b9b29a776ce0bd2d2d9637b7bdbe73567f610db3190bccaed408308fe` |
| AUP-ZU3-8GB-PYNQ4-SD25.img | 10737418240 | `8b060ece622e0ea3220bc73fb020f64e340ac850da0645437597d138d8be3286` |

Both raw candidates passed STATIC_IMAGE_CHECK and STATIC_V4_IMAGE_CHECK. Bootgen -arch zynqmp -read completed for both original vendor and SD25 firmware variants. Independent extracted boot-stage device trees reported 25000000 Hz at /axi/mmc@ff160000 max-frequency. See SD25.md for the prior early-firmware comparison and three autonomous local boots; those boots were not performed with these newly assembled distribution candidates.

Both candidates passed an additional comparison against their respective sources: identical bytes before the FAT boot partition and from the start of the root partition (109051904 bytes) to EOF, and exact matches of the extracted BOOT.BIN with the approved SD25 firmware.

## Initial distribution archive qualification (historical)

Both XZ archives passed the pinned flash utility's archive mode: the raw input digest, XZ stream integrity, and decompressed SHA-256 matched. Compression used `xz -T2 -3 -k`. The archive intended for the 8 GB board was independently decompressed into a separate raw file, checked for exact length, independently hashed, and compared byte-for-byte with the master. Result: RECEIVED_ARCHIVE_BYTE_MATCH_PASS.

| Archive | Exact bytes | SHA-256 |
|---|---:|---|
| AUP-ZU3-4GB-PYNQ4-SD25.img.xz | 2134063396 | `b38addeeef5682db1dc06b2d8e7094637d1052a84043c4d3000ae74da3c07046` |
| AUP-ZU3-8GB-PYNQ4-SD25.img.xz | 2125420012 | `c007b4afcd54abe1dd3b1e5ca6c44c01c66f10a0109363f15ab636d00d1efe84` |

A second 8 GB assembly from identical inputs passed the complete static verifier, but full-image cmp reported the first difference at byte 5824567. The prefix through byte 4194304 (start of the FAT partition) and the region from byte 109051904 (start of ext4) to EOF both matched. The result is REASSEMBLY_DIFF confined_to_FAT. A subsequent comparison of all 104857600 boot-partition bytes found exactly two differing bytes: relative sector 3184, offsets 54 and 55 (zero-based), values 0x19/0x89 and 0xac/0xad. The BPB specifies 32 reserved sectors, two FATs of 1576 sectors each, and root cluster 2. The differing bytes are the write-time field of the second root directory entry, BOOT.BIN. All other bytes, including both FAT tables, payloads, FSInfo and free-space contents, match.

On 2026-12-05, two independent boot partitions for each DDR variant were extracted from the retained pristine images and mounted separately with `rw,loop,noatime,tz=UTC`. Each received the matching pinned SD25 BOOT.BIN and `touch -a -m -d @946684800`; the firmware was compared byte-for-byte before unmount. Trials were separated by at least three seconds. Both 4 GB and 8 GB pairs passed complete 100 MiB byte comparisons (`FAT_REPRO_4GB_PASS`, `FAT_REPRO_8GB_PASS`, `FAT_TRIAL_PASS`). The timestamp is a fixed normalization value, not the firmware build date. The canonical assembler applies the same policy. This establishes deterministic FAT reconstruction for the retained inputs on the tested host. Subsequent corrected-image ext4 and complete-image trials are recorded below. Full upstream source-build reproducibility is still unverified.

## First-boot expansion fault

Read-only inspection of the independently decompressed 8 GB image confirmed that resizefs.service is enabled and invokes /usr/local/bin/resizefs.sh. The image contains growpart, partx, resize2fs, fallocate, mkswap, swapon and findmnt; the RESIZED marker and /var/swap are absent. The installed script has SHA-256 `d2e71e67ff46468f62bccee71795ce92442820b9052c6aab685188ac574a65cc`.

The script invokes growpart, partx and resize2fs without checking failure, writes RESIZED=1, then configures swap. A controlled fault-injection test of the extracted script redirected its state and log files to a temporary directory and replaced all partition, filesystem and swap commands with non-writing shell stubs. With growpart returning 2 and the remaining commands returning 0, the script returned 0 and wrote RESIZED=1. Observed result: FALSE_COMPLETION_REPRODUCED. No board, image or physical disk was modified by this test.

This was a release-blocking first-boot reliability defect in the initial images. The correction must fail on real growth errors, distinguish an already-full partition from an error, check the actual root partition, and allow an interrupted first boot to retry without duplicate fstab entries or premature completion. Validate successful, failed and interrupted cases before marking complete. Preserve the current immutable SD25 candidates for controlled boot comparison; any corrected root image requires a fresh digest and requalification. This Linux-stage defect cannot explain an FSBL-only UART stop.

## Media qualification

The returned 16 GB nominal removable card reported 15931539456 bytes and its existing BOOT.BIN matched the previously qualified 8 GB SD25 firmware. A full raw recovery image was saved privately on the qualification host, SHA-256 recorded, and a second independent direct-I/O read compared against the entire backup. Result: RECOVERY_BACKUP_AND_SECOND_READ_PASS. The backup is read-only and is not a distribution artifact.

F3 and fio were not installed on the host. In their place, the qualification uses an independently generated 15931539456-byte random data file, a full-capacity buffered write with fsync, block-device buffer flush, and direct-I/O byte comparison against the reference file. The test is guarded by card identity, exact capacity, removable status, unmounted partitions, original BOOT.BIN match, verified backup, and an exclusive media lock. The random pattern and recovery backup both have recorded checksums. The full-capacity write, fsync, block-device buffer flush and independent direct-I/O byte comparison completed successfully. The log records 15931539456 bytes read in 188.161 seconds (84.7 MB/s), FULL_MEDIA_PATTERN_PASS, and EXIT_CODE=0 at 21:51:25 UTC on 2026-12-05. At that checkpoint the card contained the random test pattern, not a bootable image. The owner physically removed and reinserted the microSD card. At 22:22:45 UTC on 2026-12-05 the host revalidated the same removable USB reader identity, exact capacity and unmounted whole-disk state. The retained random reference passed its SHA-256 check. A second independent direct-I/O comparison after reinsertion read all 15931539456 bytes in 188.809 seconds (84.4 MB/s) and returned `POST_REINSERT_FULL_MEDIA_PATTERN_PASS` at 22:26:26 UTC. No new image had been written at that checkpoint. This test does not constitute F3 certification or prove long-term endurance.

## Release gates still outstanding

- Qualify the corrected first-boot expansion service on actual hardware. The corrected assembly, including FAT and offline ext4 modifications, now passes whole-image reproducibility for both variants.
- Physically remove and reinsert the freshly flashed 8 GB candidate in the same Saturn reader, then run the independent complete direct-I/O verification before booting. The initial flash and readback passed.
- Boot the actual pristine 8 GB distribution image without JTAG initialization or U-Boot intervention. Check first-boot expansion and per-device identities, then run repeatability and privileged runtime/hardware tests.
- Run DDR/high-memory, PL DMA/interrupt, peripherals, networking and sustained stress qualification; collect failures rather than assume functionality.
- Obtain independent 8 GB and 4 GB board results. The 4 GB candidate is static-qualified only, not physically tested.
- Investigate the reported external FSBL-stage failure with exact image identity and UART trace; SD25's locally reproduced U-Boot SD failure is a distinct failure stage.

No public release is approved by these intermediate results.

## Corrected-image integration

The first corrected 8 GB assembly passed the complete static verifier. The 4 GB assembly stopped at the first-boot installer because the pristine 4 GB source had no `/etc/fstab`. Read-only inspection confirmed both variants have a FAT volume labeled `PYNQ` and the same upstream resize script and environment. The 8 GB source fstab contains `LABEL=PYNQ /boot vfat defaults,nofail 0 2`. Assembly supplies that mount entry if absent and rejects conflicting entries. The static verifier checks both the FAT volume label and root boot mount. The V4 path applies the root changes offline using e2fsprogs 1.47.4 and a fixed metadata epoch so kernel journal updates cannot introduce assembly-time variability.


## Corrected full-image reproducibility

Exact assembly source: `1a0227faa61da36302f5e8ced62d89db041fa293`. Both retained pristine V4 masters passed their original SHA-256 manifest. Seven first-boot fault-injection tests passed on the qualification host. Both independent offline ext4 reconstruction pairs passed complete byte comparisons and filesystem consistency checks. Four full independent assemblies (two per DDR variant) passed both static gates; each variant's two entire raw images matched byte-for-byte. Result: `BOTH_FULL_IMAGE_REPRO_PASS` on 2026-12-05 UTC.

| Corrected candidate | Exact raw bytes | SHA-256 |
|---|---:|---|
| 4 GB SD25 | 8319401984 | `6d922b22f0f5b79b849ede3262602a411bfd96c19648b32a709713cd5d305dfe` |
| 8 GB SD25 | 10737418240 | `fdb4af4ce54b97e34d81c725a6c249ece21ee86a858e810a4ea27503eeca42db` |

Both corrected archives passed stream integrity, decompressed SHA-256, independent extraction and complete raw comparison. Results: `RECEIVED_ARCHIVE_8GB_PASS`, `RECEIVED_ARCHIVE_4GB_PASS`, `BOTH_ARCHIVES_PASS` at 22:50:50 UTC on 2026-12-05.

| Corrected archive | Exact bytes | SHA-256 |
|---|---:|---|
| 4 GB SD25 XZ | 2134066752 | `2fc9198a60ed2d937f8a393fdbe341ab02f718d4526867a13dc1e999231d219a` |
| 8 GB SD25 XZ | 2125423268 | `a13ccd96c73e061dc7c0fa8ffc4c22e30b9e89f56d537afe982dd1953d7b6f00` |

Physical-media transfer is a separate gate. This is reproducibility of the pinned assembly pipeline and retained input images, not a full upstream source build or board qualification. The raw masters, second reconstructions, independently extracted candidates and logs remain private on the qualification host.

Evidence files: `board-20261205/full-image-repro.log`, `ext4-repro-trial.log`, `corrected-archives.log`. Qualification remains draft-only.

## Independent first-boot runtime acceptance

`verify-first-boot.py` and `test_verify_first_boot.py` were committed through `62d915571031363c63e64515db5ff754ff2a368e`. Both committed Git blob identities match the locally tested files. Twelve synthetic tests passed. The verifier is read-only and is intended to run under authorized board root privileges after a pristine cold boot. It checks the current boot's service evidence, firmware SHA-256, partition and filesystem geometry, active and persistent swap, boot mount, completion marker and machine identity. It has not yet passed on physical hardware.

For the 8 GB SD25 variant: `sudo python3 verify-first-boot.py 8GB 008c06b74fcf2cbd89704c29e199e8ad7dd6abe25a8ad8db9eed7cb48be28ae0`. Use the matching approved firmware digest for the 4 GB variant. A passing runtime verifier does not substitute for the pristine-media pre-boot readback, independent board tests or functional PL qualification.

## Corrected 8 GB image flash

The guard required the verified original recovery backup, previous full-capacity post-reinsertion media test, exact reader identity and capacity, unmounted state, known random-pattern prefix, reproducible raw master and independent archive extraction. The initial guard aborted before writing because the recovery checksum filename was incorrect. The retry corrected that filename and revalidated the backup. The pinned flash utility passed static checks, wrote the entire corrected 8 GB image, flushed writes and independently hashed exactly 10737418240 bytes using direct I/O. `WRITE_AND_FLUSH=PASS`, `READBACK_SHA256=fdb4af4ce54b97e34d81c725a6c249ece21ee86a858e810a4ea27503eeca42db`, `MEDIA_VERIFICATION=PASS` and `CORRECTED_8GB_FLASH_PASS` were recorded at 22:58:05 UTC on 2026-12-05. Evidence: `board-20261205/corrected-flash-retry.log` and `reproducible-flash-reports/`. The prior full-capacity random-pattern persistence check is distinct from the required post-reinsertion check of the newly flashed image. No pristine-image board boot or independent-board test has occurred yet.
