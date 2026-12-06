# Xiaomi BE10000 UBI verifier

Development stage: DEV-I-01 / I3
Version: 1.0

## Purpose

Read-only validation of BE10000 OpenWrt factory UBI
images and complete NAND readback files obtained
before the first UBI attach.

Supports installation workflows originating from
both Xiaomi STOCK and OpenWrt.

## Commands

be10000-ubi-verify inspect FACTORY
be10000-ubi-verify inspect-readback READBACK
be10000-ubi-verify check FACTORY
be10000-ubi-verify compare FACTORY READBACK

Only check and compare perform payload validation.

## NAND geometry

Slot size: 62914560 bytes
PEB size: 131072 bytes
LEB size: 126976 bytes
VID offset: 2048 bytes
Data offset: 4096 bytes
Physical eraseblocks per slot: 480

System reserve: 44 PEB
Bad block reserve: 40 PEB
Layout reserve: 2 PEB
EBA reserve: 1 PEB
Wear-leveling reserve: 1 PEB

User volume capacity: 436 LEB
Minimum initial rootfs_data reservation: 9 LEB

Current installer policy requires zero bad PEBs.

## Validation

- EC and VID header CRC32.
- Header reserved fields and erased padding.
- UBI geometry and image sequence consistency.
- Unique and contiguous logical eraseblocks.
- Both volume table copies and all record CRCs.
- Volume names, attributes and capacity policy.
- FIT structure and configuration.
- ARM64 kernel properties and component hashes.
- Embedded Xiaomi BE10000 DTB compatibility.
- SquashFS 4.0 superblock and table boundaries.
- Logical readback comparison independent of PEB order.

## Hardware validation

Reference: DEV-H-07-R2

OpenWrt Linux 6.18.64: PASS
Xiaomi STOCK Linux 5.4.164: PASS

Factory image check:
OpenWrt: 0.14 seconds
STOCK: 0.14 seconds

Factory and readback comparison:
OpenWrt: 0.41 seconds
STOCK: 0.40 seconds

Final laboratory regression:
50 UBI tests + 20 FIT tests + 18 security tests.
Total: 88 PASS.

## Limitations

This verifier is not a generic UBI filesystem checker.

Readback comparison is intended for freshly formatted
NAND before UBI attach or autoresize.

FIT hashes do not authenticate the firmware producer.

Trusted external SHA256 verification is mandatory.

Kernel gzip data is not fully decompressed.
SquashFS contents are not fully traversed.

The installer must prevent image substitution
between verification and flashing.

The verifier does not authorize an MTD write,
modify boot flags or activate a firmware slot.

Bit-for-bit build reproducibility has not been tested.

## Reference hashes

Factory image:
427442a284e57b26cdbd1604e75f7ac816f3d2ee34bf6a104f3fd23decb6f74f

NAND readback:
c1e501e59af5e37507be2f09b7cc67b76662ab9a5eaf7ca145cd66a214216669

Tested standalone AArch64 verifier:
79c18476b6db64c402486e0d566cf92a9eb83c8dcb0a85baa61d56e36ba180f7

## Dependencies and licensing

See DEPENDENCIES.md, DEPENDENCIES.sha256
and licenses/.

The corresponding source and build instructions
must accompany binary distribution as required
by the applicable licenses.

## DEV-J-01: fallback validation

Command:

    be10000-ubi-verify check-fallback READBACK

Supports STOCK-layout, legacy OpenWrt and native OpenWrt.
Accepts supported post-attach UBI layouts and autoresized volumes.
Rejects ambiguous LEB mappings and unsupported volume formats.
Validates static volume CRCs, FIT hashes and DTB compatibility.

Structural validation does not establish actual bootability.
The verifier never authorizes or performs flash writes.
Existing factory and sysupgrade validation policies are unchanged.
