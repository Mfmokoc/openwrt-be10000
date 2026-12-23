# Xiaomi BE10000 — Changelog

## RC04 — r0-fd8ca842

### Ethernet and hardware acceleration

- Updated PPE/EDMA RX queue mapping and backpressure.
- Added Direct Switch queue flushing before teardown.
- Updated Direct Switch mapping to physical PCIe paths.
- Integrated additional EDMA TX synchronization fixes.
- Improved wired and wireless flowtable reconciliation.
- Backported upstream flowtable teardown race fix.
- Backported hardware-aware packet steering.

### Wireless

- Updated Wireless Backports from 7.2-r77 to 7.2-r83.
- Integrated additional WDS and wireless lifecycle fixes.
- Retained stable BE10000 radio mapping and board data.

### Packages

- Added six optional networking kernel module packages.
- Added optional Docker and container networking support.
- Added optional AmneziaWG 3.1 and WireGuard support.
- Updated Linux 6.18 cryptographic package definitions
  using upstream OpenWrt implementations.

### Qualification

- Complete firmware build: PASS.
- Signed APK repository and dependency verification: PASS.
- Native sysupgrade and boot confirmation: PASS.
- User configuration and installed package preservation: PASS.
- Extroot, swap and HTTPS runtime verification: PASS.
- Factory installer static validation: PASS.
- Factory installation of the final image: not retested.
- Optional application runtime qualification: incomplete.

## RC03 — r0-bb295718

- Retained Linux 6.18.64.
- Updated Wireless Backports to 7.2-r77.
- Updated ath12k, mac80211 and cfg80211.
- Integrated automatic EMC2305 fan control.
- Improved supported sysupgrade and package recovery.
- Retained signed ABI-compatible APK repositories.
- Retained A/B installation and boot confirmation.
- Native LuCI sysupgrade on the tested hardware: PASS.

## RC02.1 — r0-d3199913

- Embedded signed revision-specific and common repositories.
- Added missing iptables-nft dependencies.
- Verified package dependency resolution.
- Retained Linux 6.18.64.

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
