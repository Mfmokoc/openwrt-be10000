Supported hardware: XIAOMI BE10000 RC01 only.
Firmware base: OpenWrt 25.12.6 SNAPSHOT.
Linux kernel: 6.18.64.

> [!WARNING]
> Do not install this firmware on other Xiaomi BE10000 hardware revisions.
> Wireless hardware may differ between revisions.

# OpenWrt firmware upgrade

STATUS: PROVISIONAL RC INSTRUCTIONS

Use only:

openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin

Expected SHA256:

9ed730dfc0b5d5ad342f0bd4f03933659262fc15ae3753308582196f3b0887d7

## Requirements

- Existing compatible BE10000 OpenWrt installation.
- Verified bootable fallback.
- Backup of user configuration.
- Stable power.
- External USB storage disconnected.

Verify image integrity before any upgrade.

Use the managed sysupgrade implementation.

Do not use factory.ubi as a sysupgrade image.
Do not assume that ordinary sysupgrade selects the
inactive slot.

Current-slot and alternate-slot semantics must be
confirmed against the installed firmware before use.

A successful image validation is not sufficient proof
of fallback availability.

Do not use force options to bypass unresolved storage,
boot-slot or rollback safety failures.

After boot, verify the expected revision and active slot.
Confirm boottrial only after health checks pass.

Exact operational commands will be finalized after
the hardware qualification of this release candidate.
