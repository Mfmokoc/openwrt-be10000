# Xiaomi BE10000 — RC03

## OpenWrt 25.12 SNAPSHOT — Linux 6.18.64

[![Release](https://img.shields.io/badge/release-v0.1.0--rc3-blue)](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc3)
![Linux](https://img.shields.io/badge/Linux-6.18.64-blue)
![Hardware](https://img.shields.io/badge/hardware-RC01-orange)
![Wireless](https://img.shields.io/badge/backports-7.2--r77-blue)

> [!WARNING]
> Supported hardware: Xiaomi BE10000 RC01 only.
>
> RC03 identifies the firmware release, not the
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
| Firmware release | RC03 |
| Release tag | v0.1.0-rc3 |
| Firmware revision | r0-bb295718 |
| Release date | 2026-12-20 |
| Runtime version | 25.12-SNAPSHOT |
| Linux | 6.18.64 |
| Wireless backports | 7.2-r77 |
| Kernel ABI | 6.18.64~07ca10d921c9cdc149219087c69fbc01-r1 |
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

**Current public release: [v0.1.0-rc3](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc3)**

| File | Purpose |
|---|---|
| [Installer archive](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc3/BE10000-r0-bb295718-installer.tar) | Verified inactive-slot installation |
| [Sysupgrade image](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc3/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin) | Upgrade an existing compatible OpenWrt installation |
| [Factory UBI image](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc3/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-factory.ubi) | Factory installer payload |
| [Initramfs image](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc3/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-initramfs-uImage.itb) | Development and recovery |
| [INSTALL.md](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc3/INSTALL.md) | Release-specific installation instructions |
| [SHA256SUMS](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc3/SHA256SUMS) | Artifact integrity verification |

- [All firmware releases](https://github.com/Mfmokoc/openwrt-be10000/releases)
- [Previous release: RC02.1](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc2.1)

Always verify the SHA256 checksums before installation.

## Main features

### System and installation

- Verified inactive-slot firmware installer.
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
- Wireless backports 7.2-r77.
- Updated ath12k, mac80211 and cfg80211.
- Native PPE Direct Switch integration.
- Compatible TPROXY and TUN packages.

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

Wireless interfaces are disabled by default on a clean
installation. English is the default LuCI language.

## What's new in RC03

RC03 introduces a substantial update to the wireless
subsystem and the firmware upgrade process.

The wireless subsystem now uses backports 7.2-r77
with updated ath12k, mac80211 and cfg80211 components.

The project retains its native Qualcomm PPE/EDMA
architecture rather than replacing the complete
networking stack with a vendor QSDK implementation.

Automatic fan control is provided through the EMC2305
hardware monitoring driver and the adapted Xiaomi
Control LuCI application.

The sysupgrade process has been extended to support
automatic migration of compatible Extroot installations,
including restoration of additional packages and
automatic reboot when required.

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

RC03 firmware-specific repository:

https://github.com/Mfmokoc/openwrt-be10000-packages/tree/main/releases/r0-bb295718

Common repository:

https://github.com/Mfmokoc/openwrt-be10000-packages/tree/main/common/25.12/aarch64_cortex-a53

Additional project software includes:

- Diskman.
- Yggdrasil.
- Yggdrasil Jumper.
- v2rayA.
- Xray-core.
- GeoIP and GeoSite data.
- Compatible LuCI integration packages.
- TPROXY and TUN kernel modules.

Kernel modules must match the exact firmware kernel ABI.

Do not mix kernel modules from different firmware
revisions or disable APK signature verification.

## Qualification status

RC03 revision r0-bb295718 has successfully completed
a real-world LuCI sysupgrade on Xiaomi BE10000 RC01
with an active Extroot installation.

| Qualification item | Status |
|---|---|
| Firmware build | PASS |
| Release artifact integrity | PASS |
| Installer archive integrity | PASS |
| Native current-slot LuCI sysupgrade | PASS |
| Automatic boot confirmation | PASS |
| Extroot migration | PASS |
| External swap activation | PASS |
| Additional package recovery | PASS |
| Pending package recovery list | Empty |
| Automatic fan control | PASS |
| Fan PWM and RPM monitoring | PASS |
| Yggdrasil service startup | PASS |
| Yggdrasil network interface initialization | PASS |
| v2rayA service startup | PASS |

Inactive-slot installation and NAND readback verification
were demonstrated during the preceding RC03 development
builds.

The final RC03 runtime verification confirmed a healthy
boot state, active external overlay, active swap and
successful package recovery.

These results describe the tested hardware and upgrade
scenario. They do not constitute exhaustive qualification
of every installation or recovery path.

## Known limitations

- Only Xiaomi BE10000 hardware revision RC01 is supported.
- RC03 remains a release candidate.
- Extended wireless performance and stability qualification
  remains ongoing, particularly for 2.4 GHz.
- Extended simultaneous operation of all three radios
  requires further qualification.
- Ethernet WAN upload performance and EDMA teardown
  remain areas for further investigation.
- Full hardware qualification of automatic boot fallback
  under all failure conditions remains incomplete.
- Extroot failure recovery with physically disconnected
  external storage has not been fully qualified.
- Direct migration from every older firmware release
  and every possible package configuration is not guaranteed.

The historical RC01 Extroot migration failure should not
be confused with the successfully tested RC03 migration
mechanism.

## Development approach

The project follows an upstream-first development policy:

**UPSTREAM → DONOR → CUSTOM**

Existing upstream implementations are preferred.
Compatible donor implementations are evaluated before
introducing project-specific changes.

The project aims to retain a modern OpenWrt userspace,
the Linux 6.18 kernel series and native Qualcomm
networking integration.

Wireless and Ethernet improvements are integrated
incrementally with compatibility checks and hardware
validation.

## Documentation

### Current release

- [RC03 installation instructions](INSTALL.md)
- [RC03 release overview](RC03.md)
- [RC03 release assets](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc3)
- [APK package repository](https://github.com/Mfmokoc/openwrt-be10000-packages)

### Additional documentation

The following documents include material from previous
release cycles. Where instructions differ, use the
release-specific RC03 installation instructions.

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

## License

The source tree retains its original licensing and
copyright notices. See COPYING, LICENSES and
component-specific license files.

## Disclaimer

This independent community project is not affiliated
with Xiaomi, Qualcomm or the official OpenWrt project.

Installing third-party firmware may cause loss of
functionality, loss of data or an unbootable device.

Use at your own risk.
