# XIAOMI BE10000 RC01 — Hardware

Firmware base: OpenWrt 25.12 SNAPSHOT
Linux kernel: 6.18.64

> [!WARNING]
> Only the XIAOMI BE10000 RC01 hardware revision
> is supported by this firmware.
> Other hardware revisions may use different wireless
> hardware and must not be used with this release.

## Supported platform

| Property | Value |
|---|---|
| Hardware revision | XIAOMI BE10000 RC01 |
| SoC | Qualcomm IPQ9574 |
| Architecture | AArch64 |
| Wireless chipset | Qualcomm QCN9274 |
| Device tree compatible | xiaomi,be10000 |
| SoC compatible | qcom,ipq9574 |
| Stock platform identifier | qcom,ipq9574-ap-al02-c4 |
| FIT configuration | config@al02-c4 |
| Flash | 256 MiB SPI-NAND |
| Physical eraseblock | 131072 bytes |
| Logical eraseblock | 126976 bytes |

## Firmware partitions

The following layout was observed on the tested device.

| Slot | Partition | Size |
|---|---|---|
| 0 | rootfs (mtd24) | 60 MiB |
| 1 | rootfs_1 (mtd25) | 60 MiB |

Partition names and numbering must be validated before
any installation. Never assume that a partition number
alone identifies a safe installation target.

## Wireless

The tested hardware uses Qualcomm QCN9274 wireless
hardware with three configured radios.

Wireless devices and default AP interfaces are disabled
on a fresh installation.

Simultaneous operation of all three radios has been tested.
Exhaustive qualification across all channel and client
combinations has not been established.

## Ethernet and LEDs

LAN and WAN connectivity have been demonstrated.
Ethernet hardware flow offload was demonstrated during
development qualification.

Ethernet throughput, WAN upload performance and EDMA
teardown require further investigation.

The firmware includes Ethernet port LEDs, front WAN
activity indication, and decorative RGB lighting.

The integrated RGB controller supports light, breath,
cycle, rainbow, star, and disabled states.

## Fan control and NFC

Automatic EMC2305 fan control, PWM adjustment and RPM
monitoring have been implemented and verified.

NFC management and decorative RGB lighting have also
been verified on the tested hardware.

## Hardware identification limitation

The current installer performs platform and partition
validation. Reliable automatic discrimination between
all Xiaomi BE10000 hardware revisions has not yet been
established.

Users must independently verify that their hardware
is the XIAOMI BE10000 RC01 revision before installation.

## RC04 hardware qualification

Wireless Backports have been updated to 7.2-r83.

PPE, EDMA and Direct Switch integration has been updated.

Native sysupgrade and runtime verification passed on
Xiaomi BE10000 RC01 with firmware r0-fd8ca842.

Factory installation of the final RC04 image was not
retested on hardware. Full line-rate Ethernet performance
and extended EDMA teardown qualification are not guaranteed.
