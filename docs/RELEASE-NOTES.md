# RC03 — r0-bb295718

Supported hardware: Xiaomi BE10000 RC01 only.

Release:

https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc3

## Platform

- OpenWrt 25.12-SNAPSHOT.
- Linux 6.18.64.
- Wireless backports 7.2-r77.
- Target qualcommbe/ipq95xx.
- Architecture aarch64_cortex-a53.
- APK package management.

## Changes

- Updated ath12k, mac80211 and cfg80211.
- Integrated PPE Direct Switch compatibility changes.
- Retained stable three-radio mapping.
- Integrated automatic EMC2305 fan control.
- Updated Xiaomi hardware management.
- Retained RGB LED and NFC management.
- Improved sysupgrade and package recovery.
- Retained signed firmware-specific APK repositories.
- Retained the independent common application repository.
- Retained inactive-slot factory installation.
- Retained native current-slot NAND sysupgrade.
- Retained automatic boot confirmation.

## Qualification

- Firmware build: PASS.
- Artifact integrity: PASS.
- LuCI sysupgrade: PASS.
- Automatic boot confirmation: PASS.
- External overlay operation: PASS.
- Swap operation: PASS.
- Package recovery: PASS.
- Automatic fan control: PASS.

Qualification applies to the tested hardware and
upgrade scenario.

RC03 remains a release candidate.

See KNOWN-ISSUES.md for remaining limitations.
