# Known issues and qualification limits

## Supported hardware

Xiaomi BE10000 hardware revision RC01 only.

RC02 is the firmware release identifier, not a
hardware revision identifier.

## Qualification

The final r0-31149fe5 build has passed image,
package, installer and source integrity checks.

The final firmware has passed hardware testing of
inactive-slot factory installation, automatic boot
confirmation and native current-slot sysupgrade.

Hardware qualification is limited to the tested
installation and upgrade scenarios.

## Ethernet

A LAN4 carrier recovery failure was observed after
network reconfiguration during RC02 testing.

The root cause has not been conclusively established.

Asymmetric WAN throughput and TCP retransmissions
remain under investigation.

## Wireless

All three radios operated simultaneously during
testing of the preceding RC02 build.

Reduced and unstable 2.4 GHz throughput was observed.

No channel restrictions have been introduced as
a workaround.

## External storage

Extroot and external rootfs are supported by the
underlying OpenWrt storage architecture.

RC02 includes post-upgrade fstab preservation and
temporary Extroot deactivation.

Hardware qualification with an active Extroot remains
pending. Recovery from multiple simultaneous
configuration restore failures is not guaranteed.

Do not reuse an old overlay containing incompatible
packages, libraries or package database state.

## Installation and rollback

Inactive-slot installation and native current-slot
sysupgrade were demonstrated on r0-31149fe5.

Both operations completed with automatic boot
confirmation without manual user intervention.

The original installer archive ownership was corrected
after testing. All installer component contents remain
identical to those used during hardware testing.

Direct stock installation and automatic rollback
still require dedicated hardware qualification.

## NFC and LEDs

Donor-based NFC management is included.
Final hardware qualification remains pending.

## Localization

English is the default LuCI language.
Additional translations are installed separately.

## Corrected RC02 revision r0-d3199913

The new revision introduces a different kernel ABI.

Package dependency resolution, signed repository access
and firmware integrity have been verified in software.
Final hardware qualification remains pending.

A migration attempt from RC01 with active Extroot did not
complete. This migration scenario remains unqualified.

Application runtime compatibility and automatic rollback
are not guaranteed by package dependency checks.
