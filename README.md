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
| Firmware revision | r0-72519dab |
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
- Explicit A/B boot confirmation.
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

## Qualification status

The final firmware build has passed software
integrity, installer packaging and repository checks.

Hardware testing of preceding RC02 builds demonstrated
inactive-slot installation, explicit boot confirmation,
native sysupgrade, Ethernet connectivity, hardware
flow offload and three-radio wireless operation.

Final hardware qualification of r0-72519dab remains
pending.

See the known issues before installing.

## Downloads

- [Firmware releases](https://github.com/Mfmokoc/openwrt-be10000/releases)
- [Signed package repository](docs/PACKAGES.md)

The project package repository must be enabled manually
after checking firmware and kernel compatibility.

## Documentation

- [Installation from OpenWrt](docs/INSTALL-OPENWRT.md)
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
