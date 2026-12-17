# BE10000 package repositories

The corrected RC02 firmware configures its signed APK
repositories automatically.

## Firmware-specific repository

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-d3199913/packages.adb

Kernel:

    6.18.64~22a6af2ea0a77b89da91800655bc44f2-r1

This repository provides 259 APK packages, including
95 kernel module packages.

## Common application repository

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/common/25.12/aarch64_cortex-a53/packages.adb

Provides independently maintained userspace applications
and LuCI components, including Diskman and Yggdrasil.

Standard OpenWrt 25.12 architecture repositories remain
available for additional applications and dependencies.

The project public signing key is included in the firmware.
The managed repository configuration is updated on first
boot following sysupgrade.

## Usage

    apk update
    apk add iptables-nft
    apk add kmod-nf-tproxy kmod-nft-tproxy kmod-tun

For the project's Yggdrasil version:

    apk add yggdrasil=0.5.15-r1 luci-proto-yggdrasil

Do not install kernel modules from a different firmware
revision, bypass signature checks or perform a blanket
package upgrade.

Package dependency resolution has passed on an extracted
r0-d3199913 firmware filesystem. This does not constitute
runtime qualification of every application.

## Previous RC02 revision

The previous r0-31149fe5 unified index is available at:

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-31149fe5/packages.adb

Previous repository paths remain available for compatibility.
The earlier revision does not contain all new kernel modules.
