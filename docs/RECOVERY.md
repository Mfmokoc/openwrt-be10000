# XIAOMI BE10000 RC01 — Recovery and boot management

Firmware base: OpenWrt 25.12.6 SNAPSHOT
Linux kernel: 6.18.64

## A/B architecture

The project uses the existing two firmware slots.
Installation is designed to preserve the currently
working firmware while writing the inactive slot.

A successful installation does not by itself prove
that the newly installed firmware can boot.

## Boot confirmation

The newly booted firmware must be checked and explicitly
confirmed within the configured trial deadline.

Use the built-in be10000-bootconfirm interface.

Never confirm a slot merely because SSH is available.

Verify the expected revision, actual active slot,
storage integrity, and basic network operation first.

## Failed installation

If an installation transaction fails:

- Preserve the complete installation log.
- Do not automatically retry destructive operations.
- Do not manually change boot flags.
- Do not reboot until the failure state has been reviewed.

## Automatic rollback

Automatic rollback support is part of the project design.

Dedicated hardware qualification of automatic rollback
remains pending. It must not be treated as a guaranteed
recovery mechanism for every possible failure.

## Recovery limitations

This project aims to support installation without UART.

However, a fully unbootable router may still require
a recovery method outside the scope of this release.

There is no universally validated manual recovery
procedure for every possible failure state.

Do not erase bootloader, calibration, license,
or boot configuration partitions.
