# XIAOMI BE10000 RC01 — Installation from OpenWrt

Firmware: OpenWrt 25.12 SNAPSHOT
Kernel: Linux 6.18.64
Release: RC02 / r0-72519dab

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

Use BE10000-RC02-r0-72519dab-installer.tar.

Expected archive SHA256:

    cea5a17408189acb7e4c3f28288aa28d68c0c3ffd4288883da948d1e282cbcd5

Expected SHA256 of the installation manifest:

    5313d54878ba3566552d5c4c0f854b0ef810a1c2dd89fec9746ce18f1df421b1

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

## Reboot and confirmation

After successful installation, review the complete
transaction log and verify the resulting boot flags.

Reboot is a separate operation.

After SSH becomes available, verify the expected
firmware revision, active slot, storage health,
and basic network operation.

The firmware uses a 600-second boot trial deadline.
Do not spend the trial period on extended diagnostics.

Use the built-in boot confirmation interface:

    /usr/sbin/be10000-bootconfirm status
    /usr/sbin/be10000-bootconfirm check

Confirm only after verifying the expected new firmware
and successful basic system operation:

    /usr/sbin/be10000-bootconfirm confirm
    /usr/sbin/be10000-bootconfirm status

Automatic rollback is implemented but has not yet
been independently qualified on hardware.


## RC02 qualification notice

The final r0-72519dab installer archive has passed
software integrity verification.

Final hardware acceptance is pending.

Do not install while external storage or swap is
in active use. Any storage shutdown procedure must
be planned separately.

Do not disconnect a mounted external drive.
