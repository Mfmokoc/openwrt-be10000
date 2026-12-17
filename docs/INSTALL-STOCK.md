Supported hardware: XIAOMI BE10000 RC01 only.

> [!IMPORTANT]
> Current corrected release: r0-d3199913.
> Hardware test results referring to r0-31149fe5 apply to the preceding build.
> Final hardware qualification of r0-d3199913 remains pending.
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

BE10000-RC02-r0-d3199913-installer.tar

Trusted archive SHA256:

22a55b329174db82d7d8e47992695ba314d43a0ea2926c03ae33f747165ab69c

Trusted SHA256SUMS SHA256:

797359953514cc5d885285790ab06fa35d063d36b44956c9e2d7e57b947c5dee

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

RC02 automatically confirms a healthy firmware boot.
No manual boot confirmation command is required.

Optional diagnostics:

    cat /etc/openwrt_release
    /usr/sbin/be10000-bootconfirm status

## Hardware qualification status

Installation directly from Xiaomi stock firmware has not yet been demonstrated on hardware.
This procedure remains experimental.


## RC02 qualification notice

The corrected r0-d3199913 installer archive has passed
software integrity verification.

Direct installation from stock firmware remains
experimental and has not been hardware-qualified.

Do not install while external storage or swap is
in active use. Any storage shutdown procedure must
be planned separately.

Do not disconnect a mounted external drive.
