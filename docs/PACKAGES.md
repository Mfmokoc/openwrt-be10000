# BE10000 package repositories

RC03 automatically configures its signed APK
repositories.

## Firmware-specific repository

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-bb295718/packages.adb

Firmware revision:

    r0-bb295718

Kernel ABI:

    6.18.64~07ca10d921c9cdc149219087c69fbc01-r1

Architecture:

    aarch64_cortex-a53

The RC03 firmware-specific repository contains
123 APK packages, including 99 kernel module packages.

## Common application repository

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/common/25.12/aarch64_cortex-a53/packages.adb

Provides independently maintained userspace applications
and LuCI components, including Diskman, Yggdrasil,
Yggdrasil Jumper, v2rayA and Xray.

Standard OpenWrt 25.12 architecture repositories remain
available for additional applications and dependencies.

The project public signing key is included in the firmware.
Managed repository configuration is synchronized following
sysupgrade.

## Usage

    apk update
    apk add iptables-nft
    apk add kmod-nf-tproxy kmod-nft-tproxy kmod-tun

For Yggdrasil:

    apk add yggdrasil luci-proto-yggdrasil

Do not install kernel modules from a different firmware
revision, bypass signature checks or perform a blanket
package upgrade.

Package availability does not constitute runtime
qualification of every application.

## Previous releases

RC02.1:

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-d3199913/packages.adb

RC02:

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-31149fe5/packages.adb

Previous repository paths remain available for their
respective firmware revisions.
