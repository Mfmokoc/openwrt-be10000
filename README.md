# Xiaomi BE10000 — RC04

[English](README.md) | [Русский](README_RUS.md) | [简体中文](README_CN.md)

## OpenWrt 25.12 SNAPSHOT — Linux 6.18.64

[![Release](https://img.shields.io/badge/release-v0.1.0--rc4-blue)](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc4)
![Linux](https://img.shields.io/badge/Linux-6.18.64-blue)
![Hardware](https://img.shields.io/badge/hardware-RC01-orange)
![Wireless](https://img.shields.io/badge/backports-7.2--r77-blue)

> [!WARNING]
> Supported hardware: Xiaomi BE10000 RC01 only.
>
> RC04 identifies the firmware release, not the
> hardware revision.
>
> Do not install on other hardware revisions.
> This is a release candidate, not a stable release.

## About

Unofficial OpenWrt firmware for the Xiaomi BE10000
router, based on the OpenWrt 25.12 branch.

The project adapts modern OpenWrt and Linux to the
Xiaomi BE10000 hardware while preserving the original
dual-slot boot architecture.

| Property | Value |
|---|---|
| Hardware revision | RC01 |
| Firmware release | RC04 |
| Release tag | v0.1.0-rc4 |
| Firmware revision | r0-fd8ca842 |
| Release date | 2026-12-20 |
| Runtime version | 25.12-SNAPSHOT |
| Linux | 6.18.64 |
| Wireless backports | 7.2-r83 |
| Kernel ABI | 6.18.64~1e3eb7b198e0fe3e87449c5f6e661db6-r1 |
| SoC | Qualcomm IPQ9574 |
| Wireless | Qualcomm QCN9274 |
| Target | qualcommbe/ipq95xx |
| Architecture | aarch64_cortex-a53 |
| Package manager | APK |
| Default LuCI language | English |

The firmware revision identifies the tested firmware
build and is not the public Git commit hash.

Exact public source identity is provided in the
SOURCE_COMMIT and SOURCE_TREE release assets.

## Downloads

**Current public release: [v0.1.0-rc4](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc4)**

| File | Purpose |
|---|---|
| [Installer archive](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/BE10000-r0-fd8ca842-installer.tar) | Inactive-slot firmware installation |
| [Sysupgrade image](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin) | Upgrade an existing compatible OpenWrt installation |
| [Factory UBI image](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-factory.ubi) | Factory installer payload |
| [Initramfs image](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-initramfs-uImage.itb) | Development and recovery |
| [INSTALL.md](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/INSTALL.md) | Release-specific installation instructions |
| [SHA256SUMS](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/SHA256SUMS) | Artifact integrity verification |

- [All firmware releases](https://github.com/Mfmokoc/openwrt-be10000/releases)
- [Previous release: RC02.1](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc2.1)

Always verify the SHA256 checksums before installation.

## Main features

### System and installation

- Inactive-slot firmware installer with integrity verification.
- NAND readback and integrity verification.
- Automatic A/B boot confirmation after boot health checks.
- Native OpenWrt NAND sysupgrade.
- Automatic Extroot migration during supported upgrades.
- Automatic restoration of additional packages.
- Automatic reboot after successful package recovery when required.
- Preservation of existing external storage data.
- LuCI Mount Points and Diskman.
- Additional filesystem support.

### Networking and wireless

- Native Qualcomm PPE and EDMA integration.
- Three wireless radios: 2.4 GHz and two 5 GHz radios.
- Wireless backports 7.2-r83 in RC04.
- Updated ath12k, mac80211 and cfg80211.
- Native PPE Direct Switch integration.
- Compatible TPROXY and TUN packages.
- Updated PPE, EDMA and Direct Switch integration in RC04.
- Improved wired and wireless flowtable reconciliation.
- Additional optional networking kernel modules.

### Hardware management

- Automatic EMC2305 fan control.
- Temperature monitoring, PWM control and fan RPM monitoring.
- Ethernet and decorative RGB LED controls.
- Donor-based NFC management.

### Software repositories

- Signed firmware-specific APK repositories.
- Signed common architecture-specific APK repository.
- Automatic repository configuration.
- ABI-compatible kernel modules.
- Additional software available through project and
  compatible OpenWrt repositories.
- Optional Docker Engine, Docker Compose and LuCI
  container management in RC04.
- Optional AmneziaWG 3.1 and WireGuard support in RC04.

Wireless interfaces are disabled by default on a clean
installation. English is the default LuCI language.

## What's new in RC04

RC04 focuses on improvements to the native Qualcomm
networking stack, wireless integration and optional
software availability.

The PPE and EDMA integration includes updated RX queue
mapping, backpressure handling, Direct Switch queue
teardown and additional TX synchronization fixes.

Wired and wireless flowtable device reconciliation
has also been updated.

RC04 incorporates upstream OpenWrt fixes for flowtable
teardown and hardware-aware packet steering.

The wireless subsystem now uses backports 7.2-r83
with updated ath12k, mac80211 and cfg80211 components.

The project retains its native Qualcomm PPE/EDMA
architecture rather than replacing the complete
networking stack with a vendor QSDK implementation.

Optional software support has been extended with
Docker, Docker Compose, AmneziaWG 3.1, WireGuard
and additional networking kernel modules.

Cryptographic kernel package definitions have been
aligned with upstream OpenWrt Linux 6.18 implementations.

The existing installation architecture, automatic boot
confirmation, hardware management and external storage
support are retained.

Dependency resolution for the new optional packages has
been verified. Their full runtime qualification is pending.

## Installation architecture

This project adapts the Xiaomi dual-slot boot architecture
to OpenWrt.

RC01 introduced a project-specific A/B installer and a
managed sysupgrade implementation.

RC02 retained the verified A/B factory installer and
restored the native OpenWrt NAND sysupgrade framework
with device-specific BE10000 integration.

RC03 retains this architecture and extends the upgrade
process with automatic Extroot and package migration.

The two installation paths are different:

| Operation | Destination |
|---|---|
| Factory installation using the project installer | Inactive slot |
| Native OpenWrt sysupgrade | Currently running slot |

The factory installer verifies the NAND readback and
preserves the currently running firmware slot.

The factory installer does not reboot the router automatically.

Automatic boot confirmation is performed after late-boot
health checks. Manual boot confirmation should not be
necessary during normal installation or upgrade.

The factory UBI image is an installation payload, not a
standard sysupgrade image. Do not interchange these files.

> [!IMPORTANT]
> Native sysupgrade replaces the currently running slot.
> The other slot may contain a different firmware version
> and is not necessarily a copy of the system immediately
> preceding the upgrade.
>
> A/B support does not guarantee recovery from every
> possible hardware or software failure.

See [INSTALL.md](INSTALL.md) for release-specific
installation and slot-switching instructions.

## Sysupgrade and Extroot

RC03 supports automatic migration of compatible Extroot
installations through the normal OpenWrt sysupgrade
process, including upgrades initiated from LuCI.

The migration process is designed to:

1. Preserve the existing system configuration and
   additional package inventory.
2. Perform native NAND sysupgrade in the active slot.
3. Start the updated firmware using the internal overlay.
4. Migrate the compatible external overlay.
5. Restore the required additional packages using
   compatible signed APK repositories.
6. Reboot automatically when required to complete
   package and service initialization.

No manual Extroot migration commands should be
necessary during a successful supported upgrade.

The migration mechanism preserves the previous external
overlay for recovery instead of automatically formatting
the external storage device.

External data partitions are not intended to be modified
by the Extroot migration process.

> [!IMPORTANT]
> Back up important configuration and external storage
> data before upgrading.
>
> Successful migration depends on storage health,
> package availability and repository compatibility.
>
> Arbitrary third-party packages, locally modified files
> and all possible external storage configurations
> are not guaranteed to migrate successfully.

Do not interrupt the upgrade or its automatic reboots.

## APK package repositories

Project packages are available from the dedicated
[BE10000 APK repository](https://github.com/Mfmokoc/openwrt-be10000-packages).

The repository architecture separates firmware-specific
packages from common architecture-specific packages.

| Repository | Scope |
|---|---|
| Firmware-specific | Kernel modules and ABI-dependent packages |
| Common | Compatible architecture-specific additional software |
| Official OpenWrt | Compatible upstream packages |

RC04 firmware-specific repository:

https://github.com/Mfmokoc/openwrt-be10000-packages/tree/main/releases/r0-fd8ca842

Common repository:

https://github.com/Mfmokoc/openwrt-be10000-packages/tree/main/common/25.12/aarch64_cortex-a53

Additional project software includes:

- Diskman.
- Compatible LuCI integration packages.

Kernel modules must match the exact firmware kernel ABI.

Do not mix kernel modules from different firmware
revisions or disable APK signature verification.

## Qualification status

RC04 revision r0-fd8ca842 successfully completed native
OpenWrt sysupgrade on Xiaomi BE10000 RC01.

Final runtime verification confirmed:

- Successful boot and automatic boot confirmation.
- Preservation of user configuration.
- Preservation of all 268 installed packages, with the
  expected base-files revision update.
- Active Extroot and swap.
- Successful HTTPS access and signed APK repository access.
- Running network, firewall, v2rayA and Yggdrasil services.

The RC04 factory installer passed static integrity checks.
All five installer components are byte-identical to those
included in the previously tested RC03 installer.

Factory installation of the final RC04 image was not
retested on hardware.

These results apply to the tested hardware and upgrade
scenarios, not every possible installation or recovery path.

## Known limitations

- Only Xiaomi BE10000 hardware revision RC01 is supported.
- RC04 remains a release candidate.
- Full line-rate Ethernet performance is not guaranteed.
- Extended EDMA teardown qualification remains incomplete.
- Direct stock installation is not fully qualified.
- Automatic rollback is not guaranteed in every failure scenario.
- External storage failure recovery is not fully qualified.
- Docker, AmneziaWG and WireGuard packages are available,
  but full runtime qualification has not been performed.
- Migration from every older firmware release and package
  configuration is not guaranteed.

## Documentation

### Current release

- [RC04 installation instructions](INSTALL.md)
- [RC04 release overview](RC04.md)
- [Previous RC03 release overview](RC03.md)
- [RC04 release assets](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc4)
- [APK package repository](https://github.com/Mfmokoc/openwrt-be10000-packages)

### Additional documentation

The following documents include material from previous
release cycles. Where instructions differ, use the
release-specific RC04 installation instructions.

- [Factory installation from OpenWrt via SSH](docs/INSTALL-OPENWRT.md)
- [Installation from stock](docs/INSTALL-STOCK.md)
- [Sysupgrade](docs/SYSUPGRADE.md)
- [Recovery](docs/RECOVERY.md)
- [Known issues](docs/KNOWN-ISSUES.md)
- [Hardware](docs/HARDWARE.md)
- [Package repositories](docs/PACKAGES.md)
- [Building from source](docs/BUILD.md)
- [Source provenance](docs/SOURCE-PROVENANCE.md)
- [Public source identity](docs/PUBLIC-SOURCE-IDENTITY.md)
- [Historical release notes](docs/RELEASE-NOTES.md)
- [Credits](docs/CREDITS.md)
- [Changelog](CHANGELOG.md)

## Disclaimer

This independent community project is not affiliated
with Xiaomi, Qualcomm or the official OpenWrt project.

Installing third-party firmware may cause loss of
functionality, loss of data or an unbootable device.

Use at your own risk.
