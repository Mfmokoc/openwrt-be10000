# XIAOMI BE10000 RC01

## OpenWrt 25.12.6 SNAPSHOT — Linux 6.18.64

![OpenWrt](https://img.shields.io/badge/OpenWrt-25.12.6%20SNAPSHOT-blue)
![Linux](https://img.shields.io/badge/Linux-6.18.64-blue)
![Hardware](https://img.shields.io/badge/Hardware-BE10000%20RC01-orange)
![Platform](https://img.shields.io/badge/Platform-IPQ9574-lightgrey)
![Status](https://img.shields.io/badge/Status-Release%20Candidate-orange)

> [!WARNING]
> **IMPORTANT — HARDWARE COMPATIBILITY**
>
> This firmware is intended exclusively for the
> **XIAOMI BE10000 RC01** hardware revision.
>
> Other Xiaomi BE10000 hardware revisions may use a
> different wireless hardware implementation.
> Their Wi-Fi hardware is not supported or qualified
> by this firmware.
>
> **Do not install this firmware on other hardware revisions.**

## About the project

Unofficial firmware based on OpenWrt 25.12.6 SNAPSHOT
with Linux kernel 6.18.64, developed specifically for
the XIAOMI BE10000 RC01 router.

The project focuses on native hardware support,
verified firmware installation, storage integrity,
and safe A/B boot management without requiring UART.

## Current firmware release

| Property | Value |
|---|---|
| Supported hardware | XIAOMI BE10000 RC01 |
| Firmware release | RC01 |
| Firmware revision | r0-0efcf8f |
| OpenWrt base | 25.12.6 SNAPSHOT |
| Runtime distribution identifier | 25.12-SNAPSHOT |
| Linux kernel | 6.18.64 |
| SoC | Qualcomm IPQ9574 |
| Wireless chipset | Qualcomm QCN9274 |
| Target | qualcommbe/ipq95xx |
| Architecture | AArch64 |
| Release status | Hardware-tested release candidate |

RC01 has passed software qualification, installation
into an inactive firmware slot from OpenWrt, NAND
readback verification, first boot, explicit boot
confirmation, and short hardware acceptance tests.

This is a release candidate, not a fully qualified
stable release.

[Download firmware and installation files](https://github.com/Mfmokoc/openwrt-be10000/releases)

## Project goals

- OpenWrt 25.12.6 SNAPSHOT with Linux 6.18.
- Native XIAOMI BE10000 RC01 hardware support.
- Installation without requiring UART access.
- Verified installation into the inactive firmware slot.
- Preservation of the existing bootable firmware.
- Explicit boot confirmation.
- Automatic rollback support.
- Managed OpenWrt sysupgrade.
- Minimal dependency on third-party OpenWrt distributions.

## Hardware support and qualification

| Component | Status |
|---|---|
| Qualcomm IPQ9574 platform | Operational |
| SPI-NAND and UBI | Verified |
| SquashFS and UBIFS overlay | Verified |
| A/B installation from OpenWrt | Verified |
| Full NAND readback | Verified |
| Explicit boot confirmation | Verified |
| Automatic rollback | Hardware qualification pending |
| Installation directly from stock firmware | Hardware qualification pending |
| Ethernet LAN and WAN | Operational |
| PPE hardware flow offload | Previously demonstrated |
| Ethernet upload performance | Further investigation required |
| QCN9274 wireless support | Implemented; extended qualification pending |
| Ethernet port LEDs | Implemented |
| Front WAN traffic indication | Verified |
| Decorative RGB lighting | Verified |
| LuCI web interface | Included |
| NFC management | Planned |
| Extroot and additional rootfs | Qualification pending |
| Managed sysupgrade | Current-release hardware qualification pending |

Wireless interfaces are disabled by default on a
fresh installation.

The default LuCI language is English. Additional
language packages are not bundled in RC01.

## A/B installation

The installer automatically determines the currently
running firmware slot and selects the inactive slot
as the installation target.

The installation procedure includes:

1. Device and partition layout validation.
2. Installation kit integrity verification.
3. NAND health validation.
4. Persistent boot environment validation.
5. Sealed firmware input verification.
6. Installation into the inactive firmware slot.
7. Full NAND readback and logical image comparison.
8. Controlled boot environment activation.
9. Separate reboot.
10. Explicit confirmation of the newly booted firmware.

The installer does not reboot the router automatically.

Automatic rollback still requires dedicated hardware
qualification.

## Installation and recovery

Read the relevant documentation before installing
or upgrading the firmware.

- [Installation from OpenWrt](docs/INSTALL-OPENWRT.md)
- [Installation from stock firmware](docs/INSTALL-STOCK.md)
- [OpenWrt sysupgrade](docs/SYSUPGRADE.md)
- [Recovery and boot management](docs/RECOVERY.md)

Do not assume that a normal sysupgrade always writes
to the inactive firmware slot.

## Firmware artifacts

| Artifact | Purpose |
|---|---|
| Installer TAR archive | Complete installation kit |
| Factory UBI image | Firmware installation payload |
| Sysupgrade image | OpenWrt firmware upgrade |
| Initramfs FIT image | Development and diagnostics |
| SHA256SUMS | Artifact integrity verification |

Always verify downloaded firmware against the published
SHA256 checksums.

## Building from source

- [Build instructions](docs/BUILD.md)
- [Source provenance](docs/SOURCE-PROVENANCE.md)

## Documentation

- [Hardware](docs/HARDWARE.md)
- [Known issues](docs/KNOWN-ISSUES.md)
- [Release notes](docs/RELEASE-NOTES.md)
- [Changelog](CHANGELOG.md)
- [Credits and acknowledgements](docs/CREDITS.md)

## License

The OpenWrt source tree retains its original licensing
and copyright notices. Individual components may be
distributed under different licenses.

See COPYING, LICENSES, and the applicable
component-specific license notices.

## Disclaimer

This is an independent community project and is not
affiliated with Xiaomi, Qualcomm, or the official
OpenWrt project.

Installing third-party firmware can result in loss of
functionality or an unbootable device.

Only use this firmware on the supported
XIAOMI BE10000 RC01 hardware revision.
