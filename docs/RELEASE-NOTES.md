# RC02 — r0-31149fe5

Supported hardware: Xiaomi BE10000 RC01.

## Changes

- Updated OpenWrt 25.12 upstream sources.
- Retained Linux kernel 6.18.64.
- Updated wireless backports to 6.18.67.
- Restored native NAND sysupgrade.
- Automatic A/B boot confirmation after late-boot health checks.
- Updated firmware slot activation policy.
- Added Extroot configuration preservation.
- Added Diskman and storage utilities.
- Added donor-based NFC management.
- Integrated EDMA TX queue safety improvements.
- Disabled incompatible default APK target feed.
- Added a signed revision-specific package repository.
- Anonymized kernel build identity.

## Qualification

Firmware build: PASS.
Artifact integrity: PASS.
Installer packaging: PASS.
Signed package repository: PASS.
Public source identity: PASS.

Hardware qualification:

- Inactive-slot factory installation: PASS.
- NAND logical readback verification: PASS.
- Automatic confirmation after factory installation: PASS.
- Native current-slot sysupgrade: PASS.
- Automatic confirmation after sysupgrade: PASS.
- Synthetic Extroot fstab preservation: PASS.
- Return to the previous RC01 firmware: PASS.
- Installer archive ownership audit: PASS.

Direct stock installation, active Extroot sysupgrade
and automatic failure rollback remain unqualified.

The corrected installer archive retains the exact
component contents used during hardware testing.

See KNOWN-ISSUES.md for remaining limitations.
