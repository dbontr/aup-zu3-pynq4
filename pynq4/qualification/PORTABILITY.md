# Cross-board boot portability qualification

## Failure definition

In November 2026, external testers reportedly observed only the ZynqMP FSBL identification and release banner on both PYNQ 4 memory variants. The corresponding Real Digital PYNQ 3.1.1 image reportedly booted. The exact UART transcript, PCB revision, image hashes and card readback are not available. Do not attribute the failure to a particular FSBL version or DDR setting from the approximate banner alone. The local U-Boot MMC multi-block read failure in [PR #10](https://github.com/dbontr/aup-zu3-toolchains/pull/10#issuecomment-6841700180) is a separate reproduced defect.

The retained EDF 2025.2 firmware and the vendor-derived SD25 firmware differ before U-Boot. SD25 preserves the variant-specific Real Digital V4 FSBL and BL31, uses the matching EDF 2025.01 U-Boot, and caps the boot-stage SD clock at 25 MHz. See [SD25 qualification](SD25.md) for independently extracted payload digests and local test results.

AMD's 2024.1 FSBL source calls XFsbl_SystemInit before XFsbl_PrintFsblBanner, and subsequently initializes the processor, ECC and board state, validates the boot device, loads partitions and performs handoff. A banner-only capture identifies a pre-BL31 symptom, not proof of a failed DDR training operation. Default FSBL logging suppresses most debug output. Use a matching, separately identified diagnostic FSBL built from the corresponding hardware platform with FSBL_DEBUG_INFO (and FSBL_DEBUG_DETAILED if needed), not an unverified production firmware substitution. If the diagnostic banner is also absent, JTAG can help inspect boot mode, program counter and FSBL error state. Do not run a DDR initialization script before a normal SD cold-boot test.

## Controlled test procedure

Select the matching variant in the [SD25 candidate manifest](SD25-MANIFEST.json).
Verify both archive and raw SHA-256 and exact byte counts against that record.
The older EDF build manifest identifies different artifacts. The SD25 manifest
is a draft qualification snapshot, not release authorization.

1. Record the physical PCB revision/assembly marking and 4G or 8G label, power supply and card make/model/capacity. A U-Boot device-tree model string is not a physical PCB identification. Use the documented EXT PWR connection and a suitable 9 V / 3 A USB-PD supply; connect PROG UART separately and use 115200 8N1.
2. On a second independently provisioned card, verify the compressed file digest, decompress it, verify the raw image digest, and use the release flash/readback procedure. Verify the complete image region after physically removing and reinserting the card, before first boot. Record exact byte count and hashes. Do not use a clone of a previously booted or expanded card.
3. On each independent board, establish the matching official Real Digital PYNQ 3.1.1 V4 image as the positive control. Capture complete power-on UART output and verify Linux/Jupyter. Keep the exact stock image identity and card verification record. Use an equivalent verified card, or repeat the same-card test after a verified reflash, to control for media.
4. Flash the matching SD25 release candidate and repeat the full verification on that same hardware/card combination. Capture the UART from before power-on until login or at least 120 seconds after the last boot-stage message. Do not interrupt autoboot. Record boot status LEDs and any reset behavior.
5. On failure, retain the card and record the last visible stage. Verify the failed card again if possible (first boot can legitimately modify the root filesystem; compare the original boot files and use pre-boot readback to establish initial identity). Do not silently swap firmware or repair isolated sectors to claim a pass.
6. If stock passes and SD25 fails, repeat on the same verified card and board; use the stock-versus-candidate boot header and partition comparisons and diagnostic FSBL build to localize the divergence. If both fail, investigate power, boot switch, media, hardware and UART first. If SD25 passes and the old candidate fails, the controlled test supports the firmware/assembly hypothesis but does not isolate a particular component.
7. After successful pristine boot, run the read-only `verify-first-boot.py` with the matching firmware digest in the SD25 manifest. Run the canonical board verifier and actual FPGA, DMA and interrupt acceptance tests. Require three independently power-cycled boots of the final immutable image, not of a manually repaired installation.

## Required evidence by visible boot stage

| Last observed stage | Investigation |
| --- | --- |
| No FSBL banner | BootROM SD recognition, boot mode, power, UART, boot header and FSBL loading |
| FSBL banner only | Exact firmware identity; processor/DDR ECC and board initialization; boot-device initialization, partition copy/validation and handoff; diagnostic FSBL or JTAG |
| BL31 only | TF-A/PMU handoff and U-Boot partition, load and execution addresses |
| U-Boot | SD host clock/mode, partition discovery, verified card, extlinux and boot files |
| Linux kernel | Kernel/device-tree compatibility, root partition and kernel messages |
| Linux login | PYNQ, XRT, overlays, Jupyter, networking and complete runtime tests |

## Qualification matrix

The three successful local SD25 cold boots preceded the replacement assembly identified in the current manifest. They establish earlier firmware boot evidence, not acceptance of the current immutable distribution.

| Target | Stock control | Current candidate cold boots | Independent flash and end-to-end qualification |
| --- | --- | --- | --- |
| Local 8 GB board | Not established for this test series | 1/3 passed | Flash, reinsertion, initialization, privileged runtime, FPGA/XRT smoke and 5 GiB userspace DDR passed; DMA/IRQ, peripherals and endurance pending |
| Independent 8 GB V4 board | Required | Not tested | Pending |
| Independent 4 GB V4 board | Required | Not tested | Pending |

Add additional PCB revisions as separate targets when evidence establishes compatibility. Local boot success is not permission to claim universal hardware support. A 4 GB candidate can be provided for explicitly labeled engineering evaluation, but must remain hardware-untested until actual 4 GB qualification. Do not designate either variant as generally compatible until independent-board evidence supports that claim.
