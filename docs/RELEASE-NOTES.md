# Xiaomi BE10000 RC04 — Release notes

> Release candidate v0.1.0-rc4, revision r0-fd8ca842.

## Platform

- Supported hardware: Xiaomi BE10000 RC01.
- OpenWrt 25.12 SNAPSHOT.
- Linux 6.18.64.
- Target: qualcommbe/ipq95xx.
- Architecture: aarch64_cortex-a53.
- Wireless Backports: 7.2-r83.
- Package manager: APK.

## Ethernet and hardware acceleration

- Updated PPE and EDMA RX queue mapping and backpressure.
- Improved wired and wireless flowtable device reconciliation.
- Added Direct Switch queue flushing before ring teardown.
- Updated Direct Switch mapping to physical PCIe paths.
- Integrated additional EDMA TX synchronization fixes.
- Backported upstream flowtable teardown race fix.
- Backported hardware-aware packet steering.

## Wireless

- Updated Wireless Backports from 7.2-r77 to 7.2-r83.
- Updated ath12k, mac80211 and cfg80211.
- Integrated additional WDS and wireless lifecycle fixes.
- Retained BE10000-specific board data and radio mapping.
- Retained existing channel availability.

## Additional networking packages

- kmod-nf-socket
- kmod-nft-socket
- kmod-inet-diag
- kmod-netlink-diag
- kmod-nfnetlink-queue
- kmod-nft-queue

## Optional application support

The build configuration includes optional packages for:

- Docker Engine and Docker CLI.
- containerd and runc.
- Docker Compose.
- LuCI Docker management.
- AmneziaWG 3.1.
- WireGuard.
- Additional container networking dependencies.

These components are not selected for inclusion in the
default firmware image.

## Linux 6.18 compatibility

Updated cryptographic kernel package definitions using
upstream OpenWrt implementations:

- ChaCha20
- ChaCha20Poly1305
- Curve25519
- Poly1305
- MD5
- SHA1

## Retained platform functionality

- Xiaomi A/B firmware architecture.
- Inactive-slot factory installer.
- Native current-slot sysupgrade.
- Automatic boot confirmation.
- Signed firmware-specific APK repositories.
- External storage support.
- Automatic EMC2305 fan control.
- RGB LED and NFC management.

## Qualification status

Passed:

- Complete firmware build and artifact integrity.
- Kernel ABI and signed APK repository verification.
- Optional package dependency resolution.
- Native sysupgrade and automatic boot confirmation.
- Preservation of user configuration and all 268 installed
  packages, including the expected base-files revision update.
- Extroot and swap runtime verification.
- HTTPS and signed APK repository access.
- Factory installer static validation.

All five installer components are byte-identical to
the previously tested RC03 installer components.

Limitations:

- Factory installation of the final RC04 image was not retested.
- Direct stock installation and automatic rollback are not
  fully qualified.
- Full line-rate Ethernet performance is not guaranteed.
- Extended EDMA teardown qualification remains incomplete.
- Docker, AmneziaWG and WireGuard runtime qualification
  remains incomplete.

The results apply only to the tested hardware and scenarios.
