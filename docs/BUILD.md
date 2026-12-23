# XIAOMI BE10000 RC03 — Building from source

> [!IMPORTANT]
> For the corrected r0-bb295718 firmware, use the
> config.buildinfo and feeds.buildinfo files distributed
> with release v0.1.0-rc3 together with the exact source
> commit documented in PUBLIC-SOURCE-IDENTITY.md.


Base: OpenWrt 25.12 SNAPSHOT
Kernel: Linux 6.18.64

## Build environment

Use a supported Linux build environment and the standard
OpenWrt build prerequisites.

Refer to the official OpenWrt documentation:

https://openwrt.org/docs/guide-developer/toolchain/start

The qualified build was produced on Debian using an
AArch64 OpenWrt toolchain.

## Source and configuration

Use the source revision documented in SOURCE-PROVENANCE.md.

The target is qualcommbe/ipq95xx and the device profile
is xiaomi_be10000.

The RC03 build configuration and pinned feed revisions
must be used to reproduce the package selection.

## Build preparation

1. Obtain the published source tree.
2. Install the standard OpenWrt build dependencies.
3. Review feeds.conf.default.
4. Obtain and check out the feed revisions recorded
   in configs/rc03.feeds.buildinfo.
5. Install the required feed packages.
6. Apply the published RC03 build configuration.
7. Run make defconfig and review the resulting selection.
8. Download the required sources.
9. Build using the standard OpenWrt build procedure.

For example, after the source and feed configuration
has been prepared:

    make defconfig
    make -j3 download
    make -j3 V=s

## Expected firmware outputs

- openwrt-qualcommbe-ipq95xx-xiaomi_be10000-initramfs-uImage.itb
- openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-factory.ubi
- openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin

The output directory is bin/targets/qualcommbe/ipq95xx.

## Important limitations

Do not install an independently built image without
appropriate image and hardware qualification.

The published RC03 installation kit contains verified
installation tools and the release factory image.

A newly built firmware image must not be substituted
into that kit without regenerating and validating
its integrity manifest.

Byte-for-byte build reproducibility has not yet
been demonstrated.

## Qualified configuration

The complete RC03 build configuration is available at:

[rc03.config](../configs/rc03.config)

Its SHA256 is:

    e845d5e0d8975ef5817f4c4267e4516582d4c4794d32c4d16cafd54326e98507

Copy this file to .config in the build tree before
running make defconfig.

## Recorded feed repositories

| Feed | Repository |
|---|---|
| luci | https://git.openwrt.org/project/luci.git |
| packages | https://git.openwrt.org/feed/packages.git |
| routing | https://git.openwrt.org/feed/routing.git |
| telephony | https://git.openwrt.org/feed/telephony.git |
| video | https://github.com/openwrt/video.git |

Use the exact revisions recorded in configs/rc03.feeds.buildinfo.

Use the recorded feed revisions rather than the
latest moving feed branches.
