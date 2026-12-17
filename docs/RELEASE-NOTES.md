# RC02 correction — r0-d3199913

Supported hardware: Xiaomi BE10000 RC01 only.

## Changes

- Automatically configured signed APK repositories.
- One firmware-specific package index per revision.
- Independent common application repository.
- Embedded repository public signing key.
- First-boot repository configuration synchronization.
- Added iptables-nft and corresponding kernel modules.
- Retained TPROXY and TUN support.
- Retained Linux 6.18.64 and wireless backports 6.18.67.
- Retained the verified inactive-slot factory installer.
- Retained native current-slot NAND sysupgrade.
- Retained automatic boot confirmation and Extroot policy.

## Qualification

- Firmware build: PASS.
- Artifact integrity: PASS.
- Installer archive ownership and integrity: PASS.
- Embedded repositories: PASS.
- Repository signature and publication: PASS.
- APK dependency resolution: PASS.

Hardware qualification of this corrected build: PENDING.

The previous RC02 hardware test results remain associated
with r0-31149fe5.

See KNOWN-ISSUES.md for remaining limitations.
