# AUP-ZU3 PYNQ 4 board definitions and image assembly

This directory generates separate EDF board definitions and assembles PYNQ 4.0 SD-card images for the AUP-ZU3 4 GB and 8 GB configurations. It uses the EDF-generated Linux images and the matching AMD AUP-ZU3 vendor overlay assets. It does not generate the Vivado hardware platform or replace the EDF image build.

## Pinned sources

- PYNQ v4.0.0: `d90670c69f7b71ea1a5d23aaa3e0ec713ff5fa9f`
- AMD AUP-ZU3: `4a12dc86e310c696c6466fd96bcb971f76b957c7`
- EDF manifest: `amd-edf-rel-v25.11.1`
- Vivado/Vitis: 2025.2

Run from a workspace containing those exact source revisions:

```sh
bash prepare-boards.sh "$PYNQ_SOURCE" "$AUP_ZU3_SOURCE" "$PYNQ_SOURCE/boards"
```

The resulting `AUP-ZU3-4GB` and `AUP-ZU3-8GB` directories each contain a `.spec`, `edf.env`, and `edf_bsp/board.dtsi`.

The AUP-ZU3 vendor device tree uses PHY constants from Linux `dt-bindings/phy/phy.h`, but the standalone EDF compiler does not have that header in its include path. The generator preserves the binding values (USB3 = 4; DisplayPort = 6) as numeric device-tree cells instead of introducing an unavailable include.

## Produced images

The current PYNQ 4.0.0 engineering evaluation images are available from [GitHub Releases](https://github.com/dbontr/aup-zu3-toolchains/releases/tag/v4.0.0-rc.1). The [qualification manifest](qualification/SD25-MANIFEST.json) records exact raw and compressed SHA-256 values, byte counts, firmware pins, assembly revision and qualification status. Release asset filenames omit the internal SD25 profile suffix; the bytes are unchanged.

Both variants passed static verification, independent assembly and archive verification. The 8 GB image passed flash and post-reinsertion readback, pristine first boot, first-boot runtime verification, FPGA/XRT smoke testing and a 5 GiB userspace DDR pattern test. The 4 GB variant has not been tested on physical hardware. Repeat cold boots, actual DMA and fabric interrupt delivery, peripheral and endurance testing, and independent board validation remain required for full qualification. The historical EDF build record below identifies inputs, not the released images.

The 4 GB and 8 GB PYNQ 4.0.0 images were built separately on Jupiter using Vivado/Vitis 2025.2 and EDF, and were retained as compressed files in private artifact store. Both image builds exited successfully. The raw images have valid MBR layouts with FAT32 boot partitions and Linux root partitions; each variant has distinct XSA, BOOT.BIN, device tree and image hashes.

| Variant | Raw image | Compressed SHA-256 | Artifact availability |
| --- | --- | --- | --- |
| 4 GB | `AUP-ZU3-4GB-4.0.0.img` | `0c6afbdaa79fa06d8dd462c73395f57e7be692130777970df834df7da4bd3d5b` | `9a9f2cca8c0a4ab7b51875e4e44f1d1c` |
| 8 GB | `AUP-ZU3-8GB-4.0.0.img` | `76f7e2532b599d9ddba87df0e5abb1df852844b2bfa8f9ce0bc0459e911918f6` | `829edfb4c11a4f60b7d63a9983fd6d3a` |

The [image manifest](IMAGE-MANIFEST.json) records exact source revisions, sizes, checksums, XSA DDR parameters, partition geometry, and supporting logs. It is a build acceptance record, not a claim of physical compatibility. Each image still requires SD-card boot, serial output, Linux memory discovery, DDR stress tests, and peripheral verification on its matching physical board. Continue to retain the official PYNQ 3.1.1 images as fallback until those tests succeed.

## Board overlay and SD-image assembly

The EDF images alone do not include the AUP-ZU3 base programmable-logic
overlay. The official AMD PYNQ 3.1.1 board images contain a board-specific
`base.bit`, `base.hwh`, `base.dtbo`, and Python driver generated with
Vivado 2024.1. The assembly tool imports the matching files and the board
example notebooks into the PYNQ 4.0 Python 3.12 environment without modifying
the bootloader, kernel, or original image.

Obtain the [official AUP-ZU3 3.1.1 images](https://www.pynq.io/) for both
memory configurations. Unpack each image and run the assembler against the
corresponding PYNQ 4 EDF output:

```sh
unzip -p AUP-ZU3-3.1.1-8gb.zip AUP-ZU3-3.1.1-8gb.img > vendor-8gb.img
sudo bash assemble-image.sh 8GB vendor-8gb.img \
  AUP-ZU3-8GB-4.0.0.img AUP-ZU3-8GB-4.0.0-overlay-candidate.img \
  zocl-8gb.ko uio_pdrv_genirq-8gb.ko

unzip -p AUP-ZU3-3.1.1-4gb.zip AUP-ZU3-3.1.1-4gb.img > vendor-4gb.img
sudo bash assemble-image.sh 4GB vendor-4gb.img \
  AUP-ZU3-4GB-4.0.0.img AUP-ZU3-4GB-4.0.0-overlay-candidate.img \
  zocl-4gb.ko uio_pdrv_genirq-4gb.ko
```

The fifth argument is the ZOCL kernel module compiled from the matching XRT source against the exact kernel used by the board variant. The sixth argument is an optional, separately compiled `uio_pdrv_genirq.ko` for kernels that lack built-in generic UIO interrupt support. The assembler validates the module name, kernel release and AArch64 architecture, installs both modules with an updated dependency index, and configures their boot-time loading. The generic UIO module uses `of_id=generic-uio` to bind the fabric device-tree node. The `xilinx` group receives read/write permission to UIO device files, and Jupyter starts after systemd module loading. XRT utilities and render-group access remain available to PYNQ and Jupyter.

If the EDF kernel already has `CONFIG_UIO_PDRV_GENIRQ=y`, omit the sixth argument. The image verifier inspects the embedded kernel configuration and accepts either the built-in driver or a compatible installed module with verified load, binding and permission settings. A matching kernel release alone cannot prove hardware behavior.

The board generator produces `edf_bsp/kernel.cfg` requesting
`CONFIG_UIO_PDRV_GENIRQ=y` and exports `PYNQ_BOARD_KCFG` to the
EDF BitBake environment. The PYNQ kernel recipe applies this fragment
for kernel builds that support it. When an existing EDF kernel lacks the
driver, the assembler can instead install an externally compiled module
whose insertion and device-tree binding have passed a live-board test.
The boot argument `uio_pdrv_genirq.of_id=generic-uio` alone does not
enable an absent driver; a loadable module also requires an explicit
`modprobe` option and boot-time loading. Static verification checks
the actual image rather than trusting the board kernel fragment.

The assembler requires root permissions to mount the disk images. It
checks both MBR partition tables, verifies pinned SHA-256 digests of the
manufacturer's variant-specific bitstream and hardware metadata, copies
to a distinct output path, and invokes the static image verifier. A failure
does not overwrite the source images.

### Manufacturer V4 boot firmware

The boot firmware generated by EDF 2025.2 is not identical to Real Digital's
AUP-ZU3 V4 firmware. An image that starts successfully on one development board
does not establish compatibility with other board revisions.

Real Digital's published PYNQ 3.1.1 archives contain DDR-specific boot
firmware for V4 boards. Their U-Boot binaries implement distro boot and
recognize `extlinux/extlinux.conf`. The PYNQ 4.0 Linux `Image`,
`system.dtb`, and root filesystem can therefore remain unchanged while
using the manufacturer firmware for the earliest boot stages.

Extract the boot package corresponding to each memory configuration:

```sh
tar -xOzf AUP-ZU3-3.1.1-8GB-21Apr2026.tar.gz boot/AUP-ZU3/BOOT.BIN > vendor-8gb-BOOT.BIN
tar -xOzf AUP-ZU3-3.1.1-4GB-21Apr2026.tar.gz boot/AUP-ZU3/BOOT.BIN > vendor-4gb-BOOT.BIN
```

Prepare separate, non-overwriting V4 images from the fully assembled PYNQ 4.0
images:

```sh
sudo bash prepare-v4-image.sh 8GB AUP-ZU3-8GB-PYNQ4-4.0.0.img \
  vendor-8gb-BOOT.BIN AUP-ZU3-8GB-PYNQ4-4.0.0-V4.img
sudo bash prepare-v4-image.sh 4GB AUP-ZU3-4GB-PYNQ4-4.0.0.img \
  vendor-4gb-BOOT.BIN AUP-ZU3-4GB-PYNQ4-4.0.0-V4.img
```

The tool verifies pinned manufacturer `BOOT.BIN` digests, validates the MBR
and extlinux boot paths, copies the original PYNQ 4.0 image, installs the canonical first-boot
initialization and boot mount entry offline, and runs the normal static
image verifier.

The PYNQ 4.0 source image must already contain the correct variant's kernel
modules, XRT configuration, FPGA overlays, `xilinx` render-group membership,
and generic UIO load and service configuration. Build it with
`assemble-image.sh`, supplying the matching ZOCL and generic UIO modules where
required; `prepare-v4-image.sh` installs the first-boot initialization but
does not repair other Linux userspace or kernel modules. Both images must pass
`verify-image.sh` independently before any
physical boot attempt.

**Static success is not full hardware qualification.** Each manufacturer-boot V4 or SD25 image requires flash/readback and cold-boot validation on its matching board revision. Consult the manifest for the specific firmware profile and completed gates. Other AUP-ZU3 revisions require their own verified firmware configuration.

The assembled engineering images are distributed as release assets rather than Git objects. The qualification manifest identifies the exact candidates and their test results. Preserve the original EDF and manufacturer images as separate inputs. The 8 GB candidate has passed local first-boot and FPGA/XRT smoke tests; independent hardware qualification and the physical 4 GB test remain open.

The manufacturer overlay is built with Vivado 2024.1, while the boot
and Linux stack come from PYNQ 4.0/EDF 2025.2. Physical validation
must establish that this combination initializes DDR, loads the FPGA,
and exposes the expected GPIO, audio, camera, and expansion peripherals.
A successful static verification is not evidence of hardware compatibility.

## 8 GB CMA configuration

The 8 GB board has approximately 2 GiB of low DDR below the 4 GiB
address boundary and an additional 6 GiB high-DDR bank beginning at
physical address `0x800000000`. Reserving 2 GiB of contiguous memory
in the low bank would leave insufficient space for the kernel and
ordinary allocations. A 2 GiB global CMA pool can instead be requested
from the high DDR bank, subject to the DMA masters' addressing support.

After assembling the **8 GB** SD image, create a separate working
copy and configure the kernel's CMA boot argument:

```sh
cp AUP-ZU3-8GB-4.0.0-overlay-candidate.img AUP-ZU3-8GB-cma2g.img
sudo bash configure-cma.sh AUP-ZU3-8GB-cma2g.img
sudo bash verify-image.sh AUP-ZU3-8GB-cma2g.img 8GB
```

The configurator validates the DDR geometry and edits only the
`/chosen/bootargs` property of `system.dtb` in the FAT32 boot
partition. It preserves the existing kernel arguments and appends:

```text
cma=2048M@0x800000000-0x900000000
```

The bootloader, kernel, and root filesystem remain unchanged. The script
refuses an unexpected board type, a conflicting CMA option, or a boot
configuration with another reserved-memory mechanism. This request is
not proof that the kernel allocated the pool.

Once Linux starts, check `/proc/cmdline`, `dmesg | grep -i cma`, and
`grep -i cma /proc/meminfo`. `CmaTotal` should report 2,097,152 KiB
if the full 2 GiB pool was reserved. The board's DDR and programmable
logic still require tests that use real DMA buffers.

Only AXI masters with high-DDR/64-bit addressing support can access
this reserved memory. Many PL DMA cores default to 32-bit addresses;
a 2 GiB high-DDR CMA pool is not a guarantee that these IP blocks can
perform DMA. Validate the address map of every intended DMA engine.
AMD's [EDF CMA procedure](https://edf.docs.amd.com/en/latest/ref/frequently-asked-questions-on-amd-edf.html)
and [Zynq UltraScale+ PL master guidance](https://xilinx-wiki.atlassian.net/wiki/spaces/A/pages/18842169/Zynq%2BUltraScale%2BPL%2BMasters/)
describe these constraints.

## Hardware inputs and verification

Each variant requires a distinct Vivado 2025.2 hardware export at `base/base.xsa`. The AMD hardware Tcl targets Vivado 2024.1 and must be reviewed and retested for 2025.2; removing its version check alone does not establish hardware compatibility.

Verify the PS DDR settings in each XSA before building:

| Variant | `PSU__DDRC__DRAM_WIDTH` | `PSU__DDRC__BG_ADDR_COUNT` |
| --- | --- | --- |
| 4 GB | `16 Bits` | `1` |
| 8 GB | `8 Bits` | `2` |

Verify high DDR bank sizes and generated device-tree memory mappings against the corresponding board before accepting boot artifacts. The EDF build does not include the programmable-logic overlay; it must be packaged by the assembly step. Preserve PYNQ 3.1.1 as the fallback image until physical board testing passes.

Use the existing PYNQ 4 `sdbuild/README.md` for Docker/EDF image-building commands. A normal rebuild invalidates the device-tree/boot shared state; do not skip that invalidation after editing `board.dtsi`, or BitBake may reuse a stale compiled tree.

The V4 assembler mounts FAT with `noatime,tz=UTC` and sets the access and
modification time of the replacement BOOT.BIN to a fixed UTC epoch value.
The timestamp does not represent the firmware build date. This prevents
wall-clock time from changing otherwise identical boot partitions.
The V4 assembler also installs the root initialization files offline with
`debugfs` (e2fsprogs 1.47.4 qualified) and a fixed `SOURCE_DATE_EPOCH`
(2026-12-01 00:00 UTC). It checks ext4 before and after the offline edit.
Both variants require the PYNQ FAT volume label and exactly one matching
`/boot` mount entry in fstab. The installer creates that entry if absent
and preserves an existing valid entry. Byte-identical reconstruction is
qualified for exact retained inputs and the qualified host toolchain, not
for a full upstream source build.

## First-boot initialization

Both image assembly paths install the same `resizefs.py` and systemd
service. The static verifier requires an uninitialized image, exact
script and unit contents, and the required target utilities.
The service validates the mounted ext4 root and on-disk SD partition
table, refreshes kernel geometry when necessary, and checks the actual
ext4 block count after growth. It creates and activates a 512 MiB
swap file without reinitializing a valid existing file. It records
`RESIZED=1` only after both expansion and swap activation succeed.
The service checks state on each boot and can recover from an
interrupted expansion or swap initialization.

Run the isolated regression tests without physical media:

```sh
python3 test-resizefs.py -v
# Run the same tests as root to exercise swap file ownership validation.
```

On a pristine physical boot, inspect `systemctl status resizefs.service`,
`journalctl -b -u resizefs.service`, `lsblk`, `df -h /` and
`swapon --show`. Require `FIRST_BOOT_RESIZE=PASS` and independently
confirm filesystem capacity and active swap. A successful firmware
boot alone does not establish this acceptance gate.

## Byte-exact SD-card qualification

A release package includes a variant-specific raw image, its compressed
archive, an externally recorded SHA-256 manifest, and build revision.
Use the trusted release SHA-256, not a digest calculated from the card.

Confirm that the compressed file expands to the exact released raw image:

```sh
bash flash-and-verify.sh archive AUP-ZU3-8GB-4.0.0.img \
  AUP-ZU3-8GB-4.0.0.img.xz "$RELEASE_RAW_SHA256"
```

Use a genuine 16 GB-or-larger card with a persistent device identifier,
not a volatile /dev/sdX name. Unmount all of its partitions. When a
card's capacity or integrity is uncertain, perform a destructive media
test (for example, F3) *before* the release image is flashed.

```sh
lsblk -o NAME,SIZE,RM,TRAN,FSTYPE,MOUNTPOINTS
ls -l /dev/disk/by-id/
sudo mkdir -p /var/log/aup-zu3-qualification

sudo bash flash-and-verify.sh flash AUP-ZU3-8GB-4.0.0.img 8GB \
  "$RELEASE_RAW_SHA256" /dev/disk/by-id/<exact-removable-card-id> \
  /var/log/aup-zu3-qualification
```

The program verifies source integrity and static image contents, writes
the SD card, flushes the device, then hashes **every byte within the
raw image region** using direct disk reads. A mismatch is a failed
qualification, even if the card appears to boot. Investigate the card
and reader, then rewrite from a known-good image rather than patching
individual corrupted offsets.

If a removable USB reader repeatedly produces corrupt bytes with the
direct-write mode, a separately named buffered-write diagnostic is available.
It retains the same source, static-image, device-identity and full direct-I/O
readback checks, but uses 1 MiB buffered writes followed by `fsync`:

```sh
sudo bash flash-and-verify.sh flash-buffered AUP-ZU3-8GB-4.0.0.img 8GB \
  "$RELEASE_RAW_SHA256" /dev/disk/by-id/<exact-removable-card-id> \
  /var/log/aup-zu3-qualification
```

A buffered-write success does not prove that the card, reader, or USB
connection is reliable; failures on earlier writes still warrant a different
known-good card and reader. The diagnostic records `MODE=flash-buffered` and
`WRITE_METHOD=buffered` in a separate report so it cannot be mistaken for a
normal direct-write trial. Neither mode repairs mismatches.

Safely disconnect and reinsert the card, unmount any auto-mounted
partitions, and perform an independent full readback:

```sh
sudo bash flash-and-verify.sh verify AUP-ZU3-8GB-4.0.0.img 8GB \
  "$RELEASE_RAW_SHA256" /dev/disk/by-id/<exact-removable-card-id> \
  /var/log/aup-zu3-qualification
```

Retain both reports. A matching readback proves that the image region
was copied correctly at the time of verification. It does not establish
hardware compatibility or perpetual flash reliability. Linux may modify
ext4 metadata on its first boot, so a raw-device hash **after boot**
is not expected to match the original release image. If previous
flashes showed inconsistent bytes, repeat the procedure with a
different quality card and USB reader.

## Release acceptance

A successful EDF image build is a packaging result, not a hardware boot test.
Run these gates on **both** AUP-ZU3 variants before distributing an image as
board-validated.

1. Run the read-only image check on the Ubuntu build guest, with
   `python3`, `mount`, and `fdtget` from the `device-tree-compiler` package:

   ```sh
   sudo bash verify-image.sh AUP-ZU3-4GB-4.0.0-overlay-candidate.img 4GB
   sudo bash verify-image.sh AUP-ZU3-8GB-4.0.0-overlay-candidate.img 8GB
   ```

   This runs read-only FAT32 and ext4 filesystem-consistency checks
   before verifying EDF boot files, PYNQ 4.0.0 userspace, the device-tree
   memory map, the base overlay, board notebooks, and enabled Jupyter
   and USB gadget services. The image is attached through a read-only
   loop device. The verifier rejects a boot-only image without the
   AUP-ZU3 base overlay and does not modify the source image.

2. Write each raw image to a separate 16 GB or larger microSD card.
   Set the physical board's BOOT switch to SD. Use a supply providing
   9 V / 3 A to the power input. Connect its **PROG UART** USB-C port
   to the test host and capture the serial console at 115200, 8N1.
   See the [AUP-ZU3 getting-started guide](https://xilinx.github.io/AUP-ZU3/getting_started.html).
   Keep UART logs for each cold boot and record the board's memory marking.

3. Confirm that FSBL, PMU firmware, TF-A, U-Boot, and Linux progress
   without errors. Use the running PYNQ 4.0 Python environment to validate
   hardware:

   ```sh
   sudo /usr/local/share/pynq-venv/bin/python verify-board.py 4GB
   # Run 8GB on the separate 8 GB board.
   ```

   The runtime test checks board identity, Linux DDR capacity, installed
   PYNQ 4.0.0, successful boot-time PL state initialization, FPGA
   programming of the base overlay, and XRT buffer
   allocation and synchronization. It also checks the generic UIO kernel
   driver (built-in or loaded), the FPGA fabric interrupt binding,
   interrupt registration, and `xilinx`-group access to the UIO device.
   The smoke test does not prove a PL-generated interrupt or DMA transfer;
   these require separate physical-peripheral exercises.
   Root permissions are required for the FPGA clock-register access.
   It must execute on the actual board, not the build host.

4. Test JupyterLab access, FPGA GPIO and board peripherals, memory
   stability under load, and at least three independent cold boots per
   memory variant. Archive the UART logs and test outcomes alongside the
   image checksums.

A release is **unverified** if a required hardware test has not been run or a gate fails. A nonempty `BOOT.BIN`, a successful EDF build, and the presence of the base overlay are necessary offline checks, but none can substitute for physical verification. The original EDF images omit the base overlay; only the assembled candidates satisfy the static image gates.
