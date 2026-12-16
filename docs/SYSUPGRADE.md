# OpenWrt sysupgrade

Supported hardware: Xiaomi BE10000 RC01 only.

Firmware revision: r0-31149fe5
Linux: 6.18.64

## Upgrade image

openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin

SHA256:

8ba2df9cac2c34cbaea70df381eec6f1a655b840bb24c223acb64717b53e4cf9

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

Native current-slot sysupgrade and automatic boot
confirmation were demonstrated on r0-31149fe5.

A synthetic enabled Extroot entry with a nonexistent
UUID was restored and automatically disabled.
The original fstab was preserved byte for byte.

Sysupgrade with a genuinely active external overlay
has not been hardware-qualified.

Do not perform an upgrade with active Extroot until
the corresponding hardware qualification is completed.

Never use force to bypass unresolved boot or storage
safety failures.

RC02 automatically confirms a healthy trial boot.
No manual boot confirmation command is required.
