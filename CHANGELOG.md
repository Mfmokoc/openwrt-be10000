# RC02 correction — r0-d3199913

- Embedded signed revision-specific and common repositories.
- Added missing iptables-nft dependencies.
- Verified package dependency resolution.
- Retained Linux 6.18.64.

# Xiaomi BE10000 — Changelog

## RC02 — r0-31149fe5

- Updated OpenWrt 25.12 upstream baseline.
- Retained Linux 6.18.64.
- Updated wireless backports to 6.18.67.
- Restored native NAND sysupgrade.
- Automatic A/B boot confirmation after late-boot health checks.
- Updated A/B activation policy.
- Added Extroot configuration preservation.
- Added Diskman and storage management packages.
- Added donor-based NFC management.
- Added EDMA TX queue safety improvements.
- Disabled incompatible default APK target feed.
- Published a revision-specific signed APK repository.
- Provided compatible TPROXY and TUN packages.
- Anonymized kernel build identity.

Final hardware qualification remains pending.


## RC01 — r0-0efcf8f

Based on OpenWrt 25.12.6 SNAPSHOT.
Linux kernel 6.18.64.

### Platform

- Xiaomi BE10000 RC01 device support.
- Qualcomm IPQ9574 platform integration.
- SPI-NAND, UBI, SquashFS and UBIFS support.

### Installation and boot

- Verified universal A/B installer.
- Sealed firmware input validation.
- Full NAND readback and logical image comparison.
- Persistent boot environment validation.
- Controlled activation and explicit boot confirmation.
- Managed sysupgrade implementation.
- Boot diagnostics and watchdog integration.

### Networking

- Qualcomm PPE and EDMA integration.
- Ethernet PHY support.
- QCN9274 wireless integration.
- Disabled-by-default wireless interfaces.

### LED controls

- Ethernet port LED support.
- Front WAN connectivity and activity indication.
- Decorative RGB lighting management.
- LuCI RGB configuration interface.
- RGB and WAN controller shell compatibility fixes.

### User interface

- English LuCI default language.
- Russian translations are not bundled.

### Qualification

- Software image qualification completed.
- Inactive-slot installation from OpenWrt demonstrated.
- First boot and explicit confirmation demonstrated.
- Short Ethernet and physical LED tests completed.

See docs/KNOWN-ISSUES.md for remaining limitations.
