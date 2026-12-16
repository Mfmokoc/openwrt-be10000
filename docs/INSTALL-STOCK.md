Supported hardware: XIAOMI BE10000 RC01 only.
Firmware base: OpenWrt 25.12 SNAPSHOT.
Linux kernel: 6.18.64.

> [!WARNING]
> Do not install this firmware on other Xiaomi BE10000 hardware revisions.
> Wireless hardware may differ between revisions.

# Installation from stock firmware

STATUS: PROVISIONAL RC INSTRUCTIONS

Hardware compatibility and installation from stock
must be confirmed before public release.

## Requirements

- Xiaomi BE10000 only.
- Working root SSH access.
- Stable power supply.
- Verified backup and bootable fallback slot.
- Sufficient free RAM in /tmp.
- External USB storage disconnected.

The installer automatically selects the inactive slot.
The installer does not reboot the router.

## Installation kit

BE10000-RC02-r0-72519dab-installer.tar

Trusted archive SHA256:

cea5a17408189acb7e4c3f28288aa28d68c0c3ffd4288883da948d1e282cbcd5

Trusted SHA256SUMS SHA256:

5313d54878ba3566552d5c4c0f854b0ef810a1c2dd89fec9746ce18f1df421b1

Obtain these expected checksums from a trusted source
independent of the transferred archive.

Transfer the archive to the router RAM filesystem.

Verify the archive before extraction or execution.

Confirm that none of the seven destination files
already exists in /tmp.

Extract all seven files directly into /tmp.
Do not extract into a nested directory.

Verify the SHA256SUMS digest against the trusted value.
Verify all six component hashes before executing the CLI.

## Supported installer commands

    /tmp/be10000-install help

    /tmp/be10000-install status SHA256SUMS_SHA256

    /tmp/be10000-install check SHA256SUMS_SHA256

    /tmp/be10000-install install SHA256SUMS_SHA256

Replace SHA256SUMS_SHA256 with the trusted manifest digest.

Run status and check first.

Do not run install unless the read-only checks pass
and the current firmware is a verified fallback.

Do not retry a failed destructive transaction automatically.

## Reboot

Installation and reboot are separate operations.

Inspect the result, readback verification and boot flags.

Reboot only after successful installation and explicit
confirmation of the expected boot target.

## First boot

Verify the firmware revision, kernel, active slot,
network connectivity and boottrial status.

Confirm the new firmware only after successful validation.

Do not confirm an unhealthy or partially booted system.

## Hardware qualification status

Installation directly from Xiaomi stock firmware has not yet been demonstrated on hardware.
This procedure remains experimental.


## RC02 qualification notice

The final r0-72519dab installer archive has passed
software integrity verification.

Final hardware acceptance is pending.

Do not install while external storage or swap is
in active use. Any storage shutdown procedure must
be planned separately.

Do not disconnect a mounted external drive.
