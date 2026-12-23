# Xiaomi BE10000 RC03 — Source provenance

## Upstream

- Project: OpenWrt
- Repository: https://github.com/openwrt/openwrt
- Baseline: OpenWrt 25.12
- Linux: 6.18.64

## Firmware source

- Firmware revision: r0-bb295718
- Release tag: v0.1.0-rc3
- Release source commit: 7137de4c6688f02eef437a981852d0e3ad88c717
- Source tree: cdc06dd50755de9d9f9037a41bab19f676ff0038
- Runtime distribution: 25.12-SNAPSHOT
- Target: qualcommbe/ipq95xx
- Architecture: aarch64_cortex-a53

See PUBLIC-SOURCE-IDENTITY.md for release source identity.

## Build configuration and feeds

- configs/rc03.config
- configs/rc03.feeds.buildinfo

## Wireless backports

- Version: 7.2-r77
- Donor: https://github.com/VIKINGYFY/immortalwrt
- Reference commit: 8207f64cbc57d12b11f78ddb5cd1ddac863f5b1a

The wireless integration retains BE10000-specific board
data and stable radio mapping.

## EMC2305 fan control

- Donor: https://github.com/VIKINGYFY/immortalwrt
- Reference commit: 20f5b27b2bf0c3314ba62914335fdf092bcd5dd4

The hardware management integration includes automatic
fan control, PWM adjustment and RPM monitoring.

## Diskman

- Donor: https://github.com/sbwml/luci-app-diskman
- Imported revision: be87fcb92c472821bcedbefbfc8b7e8d9e039449

## Credits and licensing

See CREDITS.md for upstream projects, community
references and acknowledgements.

Original copyright notices and applicable licenses
are retained for incorporated components.

## Reproducibility

Byte-for-byte build reproducibility has not been
established.
