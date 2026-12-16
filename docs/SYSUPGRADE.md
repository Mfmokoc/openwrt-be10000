# OpenWrt sysupgrade

Supported hardware: Xiaomi BE10000 RC01 only.

Firmware revision: r0-72519dab
Linux: 6.18.64

## Upgrade image

openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin

SHA256:

92e1cf90aabc333b5b2ae9bf62459f99bae1585e200c1864d71a8867bfcc4829

## Upgrade architecture

RC02 uses the native OpenWrt NAND upgrade framework.

The device-specific implementation upgrades the
currently running firmware slot while preserving
the alternate slot.

This differs from the factory installer, which
writes the inactive slot.

A verified bootable alternate slot is required.

The upgrade implementation of the currently installed
firmware determines how an upgrade is performed.

Do not assume that older firmware implements the
RC02 upgrade procedure.

## Configuration and external storage

Back up user settings, installed package information,
custom scripts and external storage configuration.

Preserving settings does not preserve all installed
packages or guarantee compatibility of an old overlay.

The intended first boot after sysupgrade uses the
internal overlay.

The original fstab is preserved when active Extroot
entries are disabled by the post-restore helper.

The normal backup location is:

    /etc/be10000-fstab.pre-sysupgrade

Compatible Extroot configuration must be reviewed
and restored manually.

No automatic external storage cleanup or package
migration is performed.

## Qualification status

Native sysupgrade with preserved settings was
demonstrated on r0-f8275304.

The final r0-72519dab Extroot integration has not yet
completed hardware qualification.

Do not perform an upgrade with active Extroot until
the corresponding hardware qualification is completed.

Never use force to bypass unresolved boot or storage
safety failures.

Confirm a trial boot only after checking firmware
identity, active slot, storage and network health.
