# Xiaomi BE10000 RC04 — Source provenance

> Final RC04 firmware build source identity.

## Upstream platform

- OpenWrt 25.12.
- Linux 6.18.64.
- Target: qualcommbe/ipq95xx.

## Development source identity

- Revision: r0-fd8ca842.
- Commit: fd8ca842e4cea5741d33b2ca0d7c1a804c8e5fb5.
- Tree: 2c77aefb143b361561faa71065e858a62f57d55d.

These identifiers describe the exact firmware build source.
Public source identity is recorded separately.

## PPE and EDMA

Donor: https://github.com/VIKINGYFY/immortalwrt

Reference revisions:

- 74bfd4b191f387e0ec0891d9ff33d7c8eb4caae3
- 4b2c5b887a231a0ab2f3f26970343cab1b0c2c30

Integration covers RX queues, backpressure, Direct Switch
queue teardown, PCIe path mapping and TX synchronization.

## Firewall flowtable

Reference: XWRT 26.12.20.

The implementation is a local adaptation of the
wired and wireless flowtable reconciliation behavior.

## Upstream networking fixes

- Source: https://github.com/openwrt/openwrt
- Reference: dad8b7a1014e362f79dc80c8f76438d6b224a28b.
- Linux flowtable fix: 8147f6e61e163af13e76e643c8524cac04f29dcc.

Integrated components:

- Linux 6.18 flowtable teardown backport (707).
- Hardware-aware netifd packet-steering.uc.

## Wireless backports

- Version: 7.2-r83.
- Donor: https://github.com/VIKINGYFY/immortalwrt
- Reference: 4b2c5b887a231a0ab2f3f26970343cab1b0c2c30.

BE10000-specific board data and stable radio mapping
are retained.

## Cryptographic package definitions

- Source: https://github.com/openwrt/openwrt
- Reference: 7b2457e9caeb8ec9d79c289e1fac507e88bc7076.

Upstream package definitions were integrated for
Linux 6.18 cryptographic library and hash modules.

## AmneziaWG

- Donor: https://github.com/2Grey/awg-openwrt
- Reference: 753be073f483cf5600b76c7af55c852509a18c08.
- Driver version: v3.1.20261113-02.
- Driver commit: 63ed35de3d3f135b17e8eae0b84949e7700303be.
- Tools version: v3.1.20260812.
- Tools commit: ee0f0a9aa34ff0a0da4b3433b9512781cfe02843.

## Docker

Docker and related packages are selected from the
existing OpenWrt package feeds.

Docker Engine: 29.6.1-r2.
Docker Compose: 5.1.4-r2.
containerd: 2.2.5-r2.
runc: 1.3.6-r2.

Exact feed revisions are recorded in feeds.buildinfo.

## Retained RC03 components

EMC2305 fan control:

- https://github.com/VIKINGYFY/immortalwrt
- 20f5b27b2bf0c3314ba62914335fdf092bcd5dd4.

Diskman:

- https://github.com/sbwml/luci-app-diskman
- be87fcb92c472821bcedbefbfc8b7e8d9e039449.

## Licensing and reproducibility

Original copyright notices and applicable licenses
must be retained for incorporated components.

Byte-for-byte build reproducibility has not been
established.
