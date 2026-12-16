# Xiaomi BE10000 — RC02

## OpenWrt 25.12 SNAPSHOT — Linux 6.18.64

> [!WARNING]
> Supported hardware: Xiaomi BE10000 RC01 only.
>
> RC02 identifies the firmware release, not the
> hardware revision.
>
> Do not install on other hardware revisions.

## About

Unofficial OpenWrt firmware for the Xiaomi BE10000
router, based on the OpenWrt 25.12 branch.

| Property | Value |
|---|---|
| Hardware revision | RC01 |
| Firmware release | RC02 |
| Firmware revision | r0-31149fe5 |
| Upstream baseline | v25.12.6 |
| Upstream update | 2026-12-12 |
| Runtime version | 25.12-SNAPSHOT |
| Linux | 6.18.64 |
| Wireless backports | 6.18.67 |
| SoC | Qualcomm IPQ9574 |
| Wireless | Qualcomm QCN9274 |
| Target | qualcommbe/ipq95xx |
| Architecture | aarch64_cortex-a53 |

## Main features

- Verified inactive-slot firmware installer.
- NAND readback and integrity verification.
- Automatic A/B boot confirmation after boot health checks.
- Native OpenWrt NAND sysupgrade.
- Preservation of Extroot configuration.
- LuCI Mount Points and Diskman.
- Additional filesystem support.
- Qualcomm PPE and EDMA integration.
- Three wireless radios.
- Ethernet and decorative RGB LED controls.
- Donor-based NFC management.
- Revision-specific signed APK repository.
- Compatible TPROXY and TUN packages.

Wireless interfaces are disabled by default.
English is the default LuCI language.

## Installation architecture

This project adapts the Xiaomi dual-slot boot architecture
to OpenWrt.

RC01 introduced a project-specific A/B installer and a
managed sysupgrade implementation. The installer writes
the inactive firmware slot, verifies the complete NAND
readback and preserves the previously running firmware.

RC02 retains the verified A/B factory installer but restores
the native OpenWrt NAND sysupgrade framework with
device-specific BE10000 integration.

The two installation paths are different:

| Operation | Destination |
|---|---|
| Factory installation using the project installer | Inactive slot |
| Native OpenWrt sysupgrade | Currently running slot |

The factory installer does not reboot the router automatically.

RC01 required explicit manual boot confirmation.
RC02 implements automatic confirmation after late-boot
health checks. Users should not need to execute a boot
confirmation command after installation or sysupgrade.

The previous bootable firmware is retained as a fallback.
See the installation and recovery instructions for
qualification limitations.

The factory UBI image is an installation payload, not a
standard sysupgrade image. Do not interchange these files.

## Qualification status

Previous RC02 builds demonstrated inactive-slot installation,
NAND readback verification, native sysupgrade, Ethernet,
hardware flow offload and three-radio wireless operation.

Automatic boot confirmation has passed 38 regression tests.
Automatic boot confirmation has been demonstrated on hardware
after both factory installation and native sysupgrade.

Extroot configuration restoration was verified using a
test configuration. Migration of an active external root
filesystem has not been qualified.

See the known issues before installing.

## Downloads

- [Firmware releases](https://github.com/Mfmokoc/openwrt-be10000/releases)
- [Signed package repository](docs/PACKAGES.md)

The project package repository must be enabled manually
after checking firmware and kernel compatibility.

## Documentation

- [Factory installation from OpenWrt via SSH](docs/INSTALL-OPENWRT.md)
- [Installation from stock](docs/INSTALL-STOCK.md)
- [Sysupgrade](docs/SYSUPGRADE.md)
- [Recovery](docs/RECOVERY.md)
- [Known issues](docs/KNOWN-ISSUES.md)
- [Hardware](docs/HARDWARE.md)
- [Building from source](docs/BUILD.md)
- [Source provenance](docs/SOURCE-PROVENANCE.md)
- [Public source identity](docs/PUBLIC-SOURCE-IDENTITY.md)
- [Release notes](docs/RELEASE-NOTES.md)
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
functionality or an unbootable device.
