# XIAOMI BE10000 RC01 — Changelog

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
