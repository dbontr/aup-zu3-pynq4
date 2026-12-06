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

## Corrected 8 GB candidate: physical first-boot failure

On 2026-12-06 UTC the card from the preceding flash trial was reported installed in the powered 8 GB board. The complete post-reinsertion preboot readback and power-on UART capture were not performed. The host flash report was rechecked, and the live Xilinx UART returned the Linux shell. No board files were modified during observation. This is not complete pristine-image acceptance.

- Board: AUP-ZU3-8GB; kernel 6.12.40-xilinx-g0900176227cc; RAM 7940 MiB; PYNQ 4.0.0; Jupyter active.
- BOOT.BIN SHA-256: `008c06b74fcf2cbd89704c29e199e8ad7dd6abe25a8ad8db9eed7cb48be28ae0` (approved pin).
- Installed resizefs.py SHA-256: `639cd404735187d39e67e3018e60bbfad1c1baad86976252869e2950591f0947`, identical to the retained assembly source (Git blob `ac2d64feb5aeb4529d631ce180fcf53043a60052`).
- SD capacity 15931539456 bytes; expanded root partition 15822470656 bytes; filesystem capacity 15470866432 bytes. Journal: `ROOT_EXPANSION=PASS sectors=30903263 blocks=3862907`.
- /var/swap active with 536866816 usable bytes (524284 KiB in /proc/swaps). No persistent swap entry or RESIZED marker printed by the targeted grep checks.
- resizefs.service Result=exit-code, ExecMainStatus=1, ActiveState=failed; journal: `FIRST_BOOT_RESIZE=FAIL: Swap did not activate`. The service was the only failed unit. First-boot runtime acceptance failed.

The target's util-linux 2.39.3 returns all five columns when invoked with `swapon --show --noheadings --raw --output NAME`. The captured row is `/var/swap file 512M 0B -2` with trailing spaces. The exact-line comparison therefore rejects active swap. On the same board, `swapon --show=NAME --noheadings --raw` returned exactly the ten bytes `2f 76 61 72 2f 73 77 61 70 0a`. The [util-linux 2.39.3 manual](https://github.com/util-linux/util-linux/blob/v2.39.3/sys-utils/swapon.8.adoc) documents the column argument to --show. This establishes a command-line compatibility defect, not a failure to allocate swap or a demonstrated activation race.

The initializer and independent verifier use the explicit --show=NAME form. Regression tests enforce the argument vector. The code correction does not change the existing flashed artifact. Test the source, reconstruct both distributions with distinct identities, and repeat the applicable qualification gates.

| Retained UART evidence | Bytes / lines | SHA-256 |
|---|---:|---|
| candidate-runtime-KPT4Ze.uart.log | 1934 / 31 | `225add77ec928cc214a48280253cb7100839b05e4d1d5e92607187983a5df6e1` |
| candidate-swap-kJP2x9.uart.log | 1368 / 26 | `c0cbbcea29087a7d2fd1dcd93cc89ec147480f1574d4bdaa8db2b0cad741162c` |
| candidate-syntax-TLPi5v.uart.log | 1161 / 16 | `9b085d0b5622575f48a7a15f771e84b76188e4867eeda61dab3b26f69c1b9cdb` |

Board administrative access remains required: sudo -n true returned 1 (password required). The 4 GB candidate has the same initializer but is hardware-untested. No release is approved.

### Swap-query correction regression evidence

On Saturn at 00:26:27 UTC on 2026-12-06, the exact four Python blobs from `ce1dfcb839df37950af2e20b5775bd4aea6c1a6f` were independently verified with `git hash-object` before execution. Python 3.14.10 ran `test-resizefs.py -v` as host root (8 tests, all passed), then `qualification/test_verify_first_boot.py -v` (13 tests, all passed). Both suites enforce the explicit `--show=NAME` column argument. Result: `SWAP_QUERY_REGRESSIONS_PASS`, exit 0. Evidence: `board-20261205/swap-query-regression-JLuDbV.log`, SHA-256 `76be92d3f0997c92e7eb2d8e0d3dfb4aa20230cb5d3f7364f1e5f6f1ca020524`. These are isolated host-side tests, not a new pristine-board runtime result. The physical command syntax was independently verified as described above. Both existing distribution artifacts remain blocked pending reconstruction and requalification.


## Swap-compatible SD25 replacement: assembly checkpoint

Assembly revision: `ce1dfcb839df37950af2e20b5775bd4aea6c1a6f`. On 2026-12-06 UTC, Saturn verified the Git blob identities of the canonical assembler, initializer, firmware patcher, static verifier, flash utility, unit tests and independent first-boot verifier. All shell syntax checks and 26 Python tests passed: 8 initialization, 13 runtime-verifier, and 5 SD25 firmware tests. Both pristine V4 input checksums and both pinned SD25 firmware checksums passed before assembly.

| Retained pristine input | SHA-256 |
|---|---|
| AUP-ZU3-4GB-PYNQ4-4.0.0-V4.img | `8e596691b909fe770624c6c3df1dc7932d42f059bab715c1256793a4ab52a277` |
| AUP-ZU3-8GB-PYNQ4-4.0.0-V4.img | `bc4c33d48aa1f335f52143583e2d9d610a235948460b374341d4cf6806147f9b` |

Two independent 8 GB complete raw assemblies passed the canonical static checks and whole-image byte comparison. Each image is exactly 10737418240 bytes with SHA-256 `215a1b3a97a2780193beca594e208fc1d58880174af0555dd0df865ee744b69d`. Result: `8GB_FULL_IMAGE_REPRO_PASS`. This artifact is distinct from the earlier failed image. At the 00:36:06 UTC checkpoint, the assembly job was live and writing the 8 GB XZ archive; the archive gate and 4 GB replacement assembly were not yet complete. The job retains primary, independent and independently extracted images in a separate private evidence directory, `board-20261205/swap-qualified-candidates-ce1dfcb/`, with `qualification.log`. The historical candidate manifest must not be used as the replacement image manifest.

### Preliminary subsystem observations (earlier flashed 8 GB artifact only)

Read-only UART checks on the installed earlier image found the PL startup service successful (ExecMainStatus=0, nonzero start timestamp), active Jupyter and USB gadget services, XRT render node, four AXI performance-monitor UIO devices and a fabric UIO device with xilinx group read/write access. The fabric interrupt is registered, but its observed event counters were zero. The FPGA manager reported `unknown`; no overlay was programmed during this check. Local HTTP requests returned 301 on port 80 and 302 on port 9090. The USB network interface existed but reported link down. External network transport, actual FPGA programming, DMA, delivered interrupts and high-memory/stress testing are not qualified by these observations.

Retained UART captures:
- Subsystem inventory: 1923 bytes, 28 lines, SHA-256 `0415ae1cc3133390c4e92fff6bd3089c0f9cc103a2f97920be437acf26fab6d0`.
- HTTP and UIO probe: 538 bytes, 11 lines, SHA-256 `c3b0064f3bb8f6a9b4e41d462b90aca17d71d6e4446a871b192731ba035109a9`.

The powered board still contains the earlier image, not the replacement. The root-only board verifier requires administrator authentication. DMA/IRQ qualification also requires the verified Vivado-built loopback BIT/HWH pair; the existing Tcl source is not evidence of a completed hardware build. No physical replacement-image test or release approval is claimed at this checkpoint.


### Replacement archive and physical transfer checkpoint

The replacement 8 GB archive passed XZ integrity verification and independent extraction with a complete byte comparison against the raw master. Both independent 4 GB raw assemblies passed static qualification and whole-image comparison.

| Replacement artifact | Exact bytes | SHA-256 |
|---|---:|---|
| 8 GB raw | 10737418240 | `215a1b3a97a2780193beca594e208fc1d58880174af0555dd0df865ee744b69d` |
| 8 GB XZ | 2125423304 | `a5339caa8e7375b6ac7f43866c27bc593729b6018b4364603330aeb1b1735b16` |
| 4 GB raw | 8319401984 | `75faa8f0e4d11d9d67fd5557918479e698194fc95b648574f6abab2053725e60` |

The 4 GB archive gate was not complete at this checkpoint. The current SD25 manifest identifies the replacement candidates; historical failed-image identities remain preserved in the predecessor manifest at `9e9709ef8811c523928782ddf4fec5ccc124aa66`.

On 2026-12-06 UTC the original qualification card was reconnected. The reader enumerated with its recorded serial identity and exact capacity after an initial USB enumeration error; the two existing partition sizes matched the expanded board installation. The guarded flash preflight revalidated the original recovery backup checksum, the installed BOOT.BIN and resizefs.py digests, the persistent reader identity, removable/unmounted state, and the exact source blobs. Results: `RETURNED_BOARD_IMAGE_IDENTITY_PASS` and `FLASH_PREFLIGHT_PASS`. The canonical buffered flash utility independently verified the extracted replacement source digest and static image check. The 10 GiB write began at 00:42:56 UTC. At 00:44:34 UTC the complete input had been submitted to buffered writes, but the write flush and direct-I/O readback had not yet returned a pass. Do not remove or boot the card until the report contains both `WRITE_AND_FLUSH=PASS` and `MEDIA_VERIFICATION=PASS`, the matching raw digest, and the job exits zero. A separate post-reinsertion readback must pass before the first cold boot.

Evidence: `board-20261205/swap-qualified-candidates-ce1dfcb/qualification.log`, `replacement-flash.log`, and `flash-reports/8GB-flash-buffered-20261206T004256Z.txt` in the same qualification directory. No release is approved.


### Complete replacement assembly and archive qualification

At 00:44:47 UTC on 2026-12-06, the 4 GB XZ archive passed integrity verification, independent extraction and complete byte comparison. Its exact size is 2134066788 bytes and SHA-256 is `eb50e8adad281c3348aa0c3dbed7d2594f5df63eb1dedb133d0992019637ea70`. The 4 GB raw image SHA-256 remains `75faa8f0e4d11d9d67fd5557918479e698194fc95b648574f6abab2053725e60`.

The complete assembly and archive job recorded `BOTH_REPLACEMENT_IMAGES_PASS` and `QUALIFICATION_EXIT=0`. The finalized `qualification.log` SHA-256 is `f8223d4fe49ab8425f357536cdf8695feeaf56429c337d7cce443a718ac4022e`. Both replacement distributions therefore have passed static checks, independent raw reconstruction and archive integrity. Physical qualification remains separate. The 8 GB flash job was still live at the 00:45:48 UTC checkpoint; the initial write/flush and full readback acceptance markers had not yet been observed.


### Replacement 8 GB archive-derived flash and direct readback

The guarded flash job completed at 00:55:33 UTC on 2026-12-06 with `FLASH_EXIT=0`, `WRITE_AND_FLUSH=PASS`, `MEDIA_VERIFICATION=PASS` and `REPLACEMENT_8GB_FLASH_PASS`. Full direct-I/O readback of 10737418240 bytes returned SHA-256 `215a1b3a97a2780193beca594e208fc1d58880174af0555dd0df865ee744b69d`, identical to the independently extracted replacement archive and the canonical raw image. The target capacity was 15931539456 bytes. Report: `8GB-flash-buffered-20261206T004256Z.txt`, SHA-256 `4a5370b6128e2edf09982c07dc9c45f19a639f2ff088e874aeeaf4cdc1e2210e`. The finalized `replacement-flash.log` SHA-256 is `64f83e6710ff5be0bfc8d52bb8dfd281e497a9ddceff837568d67153eac603a2`.

At 01:00:16 UTC the disk and both partitions were unmounted and the media qualification lock was absent. The pre-reinsertion reader enumeration timestamp was `USEC_INITIALIZED=276041238429`. Result: `SAFE_TO_REINSERT`. The next gate requires physical removal and reinsertion in the host reader, followed by a separate read-only full-image verification before boot. The board has not yet booted this replacement. No physical runtime pass or release approval is claimed.

### Replacement 8 GB post-reinsertion persistence

On 2026-12-06 UTC, the reader was physically disconnected and reconnected before boot. Its persistent USB identity and capacity of 15931539456 bytes matched the flash report. The kernel enumeration timestamp changed from 276041238429 to 277374472193 microseconds. Both partitions remained unmounted. The canonical flash utility ran in read-only `verify` mode with Git blob `74cfc0d87b174344e7c87ab2684dcf3a60d0bf8a`.

The separate direct-I/O readback of all 10737418240 image bytes completed at 01:06:05 UTC, with `MEDIA_VERIFICATION=PASS`, `REINSERT_VERIFY_EXIT=0`, and matching SHA-256 `215a1b3a97a2780193beca594e208fc1d58880174af0555dd0df865ee744b69d`. The report is `8GB-verify-20261206T010355Z.txt` (SHA-256 `bcc700513136f3a83f1e93398815a0f4b17ae107b35c5983b8109ef09f820edf`). The finalized `reinsert-verify.log` SHA-256 is `3f3c90d47ae0fa7be1d718649228a804132d96d879c24713e96160aff245116f`. The disk and both partitions were unmounted, and the media lock was absent at the final gate. Result: `AUP_REINSERT_GATE_PASS`. Physical media acceptance of this 8 GB transfer is complete. Pristine boot, runtime qualification, and independent-board qualification remain separate gates.

### Replacement 8 GB pristine cold boot and first-boot initialization

The physically verified card was transferred to the powered-off local 8 GB board. UART capture was armed at 01:06:33 UTC on 2026-12-06 before the owner reported power-on. The first boot reached automatic Linux login without manual interruption or image repair. The snapshot was inspected at 01:12:07 UTC and preserves the FSBL 2024.1 identification, BL31 v2.10.0 handoff, U-Boot 2025.01-g5e0d8abc7e09, effective 8 GiB DRAM, Linux 6.12.40-xilinx-g0900176227cc, and Ubuntu 24.04 shell. This is cold boot 1 of the three required for the current replacement image.

The running board returned identity AUP-ZU3-8GB, 7940 MiB RAM, and the pinned BOOT.BIN SHA-256 `008c06b74fcf2cbd89704c29e199e8ad7dd6abe25a8ad8db9eed7cb48be28ae0`. The installed initializer SHA-256 `d92ff1278c3c49d1780c2c24630af4bd30153a4988de938422d156eb8b12a27b` matched the retained assembly source. The root and boot filesystems were mounted from /dev/mmcblk0p2 and /dev/mmcblk0p1, respectively. The disk contained 31116288 sectors, the root started at sector 212992 and expanded to 30903263 sectors; the ext4 filesystem reported 15470866432 bytes. The resize service returned Result=success, ExecMainStatus=0, ActiveState=active and a nonzero execution timestamp. Current-boot journal markers were `ROOT_EXPANSION=PASS sectors=30903263 blocks=3862907`, `SWAP=PASS`, and `FIRST_BOOT_RESIZE=PASS`. The completion marker and persistent boot and swap entries were present. The active swap file was a root-owned regular file, mode 0600, link count 1, size 536870912 bytes. The PL initialization service completed with exit status 0; no failed systemd units were listed. Jupyter and the USB gadget service were active. The installed PYNQ Python environment reported 4.0.0 and localhost HTTP port 9090 returned 302.

The unprivileged XRT allocation probe returned exit 1 with `RuntimeError: Overlay is not downloaded`; it did not test an allocated buffer after programming. The read-only canonical first-boot verifier and hardware smoke test require board administrator access; `sudo -n true` returned exit 1, password required. Actual FPGA programming, XRT synchronization, AXI DMA transfers, delivered interrupts, DDR stress, peripherals and external network transport remain unqualified. The UART log also includes display probe error -22, missing regulatory.db, and a DRM reserved-memory warning. These observations are not evidence of a failed boot, but display/WLAN and DRM functionality remain unresolved. The Python apport exception hook also emitted a package-manager detection error during the unsuccessful allocation probe. No claim of complete runtime or peripheral qualification is made.

| Retained evidence | Bytes / lines | SHA-256 |
|---|---:|---|
| first-boot-pristine-capture.log | 46338 / 640 | `0f353223342bd2e8dea9d5ba1a551285406cbe37d3ea6fcdb3a65325cc166d97` |
| first-boot-runtime-capture.log | 52916 / 748 | `bd131102d7c2ffeb06167fd1de87961efdf3c41050f6da5e10ba6b2f599f4086` |

The first-boot initialization defect is resolved on a pristine, archive-derived, independently read-back physical image. Two more physical cold boots, privileged runtime verification, hardware acceptance and independent-board tests remain required.

### Replacement 8 GB userspace DDR pattern test

At 01:22:12 UTC on 2026-12-06, the ordinary board user completed two full address-dependent write/read comparisons of a 5 GiB NumPy uint64 allocation. Before allocation, MemAvailable was 7728008 kB. For each seed (0x123456789abcdef0 and 0xfedcba9876543210), the test filled every element with its virtual array index XOR the seed, in chunks of 8388608 uint64 elements, then compared every chunk to independently regenerated expected values. Both seeds returned PASS, followed by `DDR_5GIB_PATTERN_PASS` and `DDR_RC=0`. No administrator credential was transmitted. The 120-second timeout did not expire. This validates a large userspace memory workload but does not establish specific physical DDR address coverage, independently prove absence of paging, replace PL DMA/IRQ testing, or constitute extended endurance qualification.

Retained evidence: `ddr-pattern-runtime-capture.log`, 53788 bytes / 759 lines, SHA-256 `2a34fbe9e487accad776b18e8409e0e4500b339738b0bc35ec5d72841e3c1670`. The privileged verifier remains pending owner authentication.

### Replacement 8 GB privileged first-boot and FPGA smoke verification

On 2026-12-06 the owner authenticated directly over the existing UART console. The board reported UID 0, hostname pynq, and device-tree identity AUP-ZU3-8GB. Capture resumed after authentication; no credential was transmitted by the qualification automation. The existing booted replacement was not reflashed, repaired, or rebooted. The canonical scripts were transferred to a private temporary directory, with Git blob verification on Saturn and byte-for-byte SHA-256 verification on the board before each execution.

| Verifier | Git blob | SHA-256 | Exit |
|---|---|---|---:|
| qualification/verify-first-boot.py | `d9e6fe9cc71650c76e9deb449bab0d88c54f1511` | `edf895d0df4ca0a15d9b993444a74e1a4faa74bdbf4822eb350f1ecc23cc8d04` | 0 |
| verify-board.py | `9d8aff73501a06653b43b7f115c69b3c76208f23` | `34cc76b072c3aab46987034dbfdd98822459d9ca9c985016db6cd7a3374bfd34` | 0 |

The first-boot verifier ran against the pinned 8 GB BOOT.BIN digest `008c06b74fcf2cbd89704c29e199e8ad7dd6abe25a8ad8db9eed7cb48be28ae0`. It verified the SD FAT and ext4 mount sources, PYNQ boot label, exact firmware, successful initializer and all completion markers in the current boot journal, 512-byte MBR geometry, non-overlapping partition extents, agreement of disk and kernel geometry, root expansion to within one alignment unit of the media end, full ext4 superblock coverage, singular persistent completion/boot/swap entries, active 512 MiB root-owned private swap with a valid signature, and initialized machine identity. The disk had 31116288 sectors; root start 212992 and length 30903263 sectors. Result: `FIRST_BOOT_RUNTIME_VERIFICATION=PASS`, `FIRST_BOOT_VERIFY_RC=0`.

The canonical board verifier ran under the installed PYNQ virtual environment with a 90-second timeout. It verified the successful PL startup service, XRT metadata utility, running kernel configuration, generic UIO driver, fabric interrupt device-tree node, UIO registration and interrupt listing, xilinx-group read/write permission, correct board identity, 7.75 GiB Linux DDR capacity, PYNQ release 4.0.0, installed base.bit and base.hwh, overlay interrupt UIO mappings, actual base-overlay programming, mapped IP, GPIO driver initialization, FPGA manager operating state, and XRT buffer allocation and synchronization. Result: `HARDWARE_SMOKE_TEST=PASS`, `BOARD_VERIFY_RC=0`. The timeout did not expire. This supersedes the earlier unprivileged allocation failure caused by the absent overlay, without modifying the immutable distribution artifacts.

Retained snapshot on Saturn at 03:12:57 UTC: `board-20261205/swap-qualified-candidates-ce1dfcb/privileged-runtime-capture.log`, 8391 bytes, SHA-256 `fc04d1b2b8a86d66240263ac52acb424d44ea6c4b4bed8a1f4bad1a9eca1f67f`. `AUP_EVIDENCE_SNAPSHOT_PASS` was observed. The current candidate has passed its first cold boot, canonical privileged runtime verifier, FPGA/XRT smoke test, and the previously recorded 5 GiB userspace DDR test. Actual AXI DMA payload movement, delivered PL interrupts (as opposed to registration), physical peripheral operation, external network transport, extended endurance, two additional cold boots, and independent-board tests remain unqualified. The verified Vivado-built DMA/IRQ qualification BIT/HWH pair was absent from the local qualification directory and Vivado was not on Saturn's PATH. Both distributions remain engineering candidates; no release approval is asserted.
