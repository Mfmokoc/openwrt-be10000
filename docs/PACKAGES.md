# BE10000 package repository

Firmware revision: r0-72519dab
Architecture: aarch64_cortex-a53
Linux: 6.18.64

Kernel ABI:
e071158f49288ef5b21e31d203c75065

## Repository

https://mfmokoc.github.io/openwrt-be10000-packages/releases/r0-72519dab/

The repository contains 248 APK packages, including
92 kernel module packages and four signed indexes.

The incompatible official target repository is
disabled in the firmware configuration.

The project repository is not enabled automatically.

## Manual configuration

Before enabling a project repository, verify the
running firmware revision, kernel ABI and trusted
repository signing key.

The four repository paths are:

- targets/qualcommbe/ipq95xx/packages/packages.adb
- packages/aarch64_cortex-a53/base/packages.adb
- packages/aarch64_cortex-a53/luci/packages.adb
- packages/aarch64_cortex-a53/packages/packages.adb

Do not mix packages from incompatible firmware
revisions or kernel ABI versions.

Keep APK signature verification enabled.

Previous repository versions remain available.
