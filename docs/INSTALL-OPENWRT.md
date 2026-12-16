# XIAOMI BE10000 RC01 — Installation from OpenWrt

Firmware: OpenWrt 25.12 SNAPSHOT
Kernel: Linux 6.18.64
Release: RC02 / r0-31149fe5

> [!WARNING]
> Only the XIAOMI BE10000 RC01 hardware revision is
> supported. Do not install on another hardware revision.

## Qualification status

Installation using the A/B installer has been
demonstrated on the supported hardware from a
previous confirmed project firmware.

Installation from arbitrary third-party OpenWrt
builds has not been established.

## Requirements

- Working SSH access.
- Independently verified supported hardware revision.
- A confirmed and working active firmware slot.
- A verified release installer archive.
- Adequate RAM and temporary storage.
- Stable power.
- No attached external storage during installation.

## Installation kit

Use BE10000-RC02-r0-31149fe5-installer.tar.

Expected archive SHA256:

    a710a7214474191abc74b0d7a4f92c8a8cf64b9d75b160e8325c6ec7ef14b1a4

Expected SHA256 of the installation manifest:

    4f7e1e1d42339d2205a91f267422398d78ec427fd162c152dc46ac026893a132

Verify the archive before extraction. Extract the
seven expected kit files into a private temporary
directory for verification.

Verify SHA256SUMS against the trusted manifest digest,
then verify all six listed components.

The installer expects the verified kit files directly
under /tmp. Do not overwrite unrelated files or follow
unexpected symbolic links.

Ensure the installer and its helper executables are
executable and owned by root.

## Read-only checks

Use the trusted manifest SHA256 as the argument:

    /tmp/be10000-install status MANIFEST_SHA256
    /tmp/be10000-install check MANIFEST_SHA256

Both operations must succeed.

Review the reported active slot, inactive target,
partition layout, NAND health, and boot environment.

## Installation

Only proceed after explicitly accepting that the
inactive slot will be overwritten.

    /tmp/be10000-install install MANIFEST_SHA256

Replace MANIFEST_SHA256 with the verified 64-character
manifest digest.

The installer selects the inactive slot, verifies
the sealed firmware input, writes and reads back the
image, and performs controlled boot activation.

Do not reboot if any validation or transaction fails.
Do not automatically retry a failed write.

## Reboot and automatic confirmation

After successful installation, review the installer
result and boot flags, then reboot the router.

    reboot

RC02 automatically confirms a healthy firmware boot
after late-boot health checks.

No manual boot confirmation command is required.

Optional read-only diagnostics:

    /usr/sbin/be10000-bootconfirm status

The expected final state is boot_state=confirmed.

The boot trial deadline is 600 seconds. Automatic
rollback remains subject to its safety conditions.

## RC02 qualification notice

The final r0-31149fe5 installer archive has passed
software integrity verification.

Final hardware acceptance is pending.

Do not install while external storage or swap is
in active use. Any storage shutdown procedure must
be planned separately.

Do not disconnect a mounted external drive.
