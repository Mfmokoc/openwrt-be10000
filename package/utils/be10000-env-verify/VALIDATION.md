# Xiaomi BE10000 — DEV-I-01 / I6

## Scope

Persistent boot environment validation and protected
A/B activation transaction.

Base: OpenWrt 25.12.
Hardware test firmware: DEV-H-07-R2.
Hardware test kernel: Linux 6.18.64.

## Implemented functionality

- Persistent APPSBLENV CRC32 and structure validation.
- Validation of the six A/B boot flags.
- Comparison of environment variables before and after activation.
- Detection of unexpected environment changes.
- Protected activation under the common A/B lock.
- Private transaction workspace.
- Storage uncertainty and write-pending markers.
- Sealed NAND write, readback and activation.
- Strict CAS backend for OpenWrt.
- NVRAM activation backend for STOCK.
- Manual boot confirmation.
- Packaging of be10000-env-verify.

## Validation results

Development and regression tests:

- State machine: 1568 scenarios exercised.
- ENV backend regression: 68/68 PASS.
- ENV validator: 24/24 PASS.
- ENV comparison: 23/23 PASS.
- Integrated persistent ENV regression: 132/132 PASS.
- Activation transaction regression: 24/24 PASS.

Native hardware validation:

- Unified dry-run: PASS.
- Physical ENV activation: PASS.
- Sealed write and activation under the same lock: PASS.
- Trial boot: PASS.
- Return to STOCK without manual confirmation: STATE PASS.
- Manual boot confirmation: PASS.
- Confirmed reboot: PASS.

Activation changed only flag_ota_reboot.
The remaining 56 environment variables were preserved
during the tested activation transaction.

The return to STOCK was confirmed by actual system state
and persistent ENV. A direct timeout message at 600 seconds
was not captured in the retained bootlogs.

## Package validation

Package: be10000-env-verify
Version: 1.0-r1
Architecture: aarch64_cortex-a53
License: GPL-2.0-only
Installation path: /usr/sbin/be10000-env-verify

- Package compilation: PASS.
- APK metadata inspection: PASS.
- Staged executable ELF architecture: PASS.
- Staged executable static linkage: PASS.
- Device package integration: PASS.
- Source SHA256 matches previously validated source.
- Installer shell syntax: PASS.
- Git diff check: PASS.

The packaged binary has not been independently retested
on hardware. Its source is identical to the validated source.

## Current limitations

- Actual write and activation guards currently permit
  STOCK slot0 to OpenWrt slot1 only.
- Universal public installer remains an I7 task.
- Reverse-direction and OpenWrt-to-OpenWrt hardware
  validation remain pending.
- The STOCK NVRAM backend does not provide CAS.
- External STOCK OTA processes may not honor the project lock.
- APPSBLENV is not redundant.
- RAM markers do not survive reboot or power loss.
- Absolute protection against power interruption during
  environment commit cannot be guaranteed.
- Changes to eth3addr, eth4addr and eth5addr observed across
  a boot cycle require separate investigation.
- Installed UBI requires a validation policy distinct from
  strict factory image validation.

## Hardware state at I6 completion checkpoint

- Active firmware: DEV-H-07-R2.
- Active slot: 1.
- Active partition: rootfs_1 / mtd25.
- Boot state: confirmed.
- STOCK preserved in slot0 / mtd24.
- Confirmed reboot: PASS.

## Next stage

I7: Universal installer.

Extend the validated transaction architecture to both slots
and both supported operating environments without weakening
the critical NAND and ENV safety checks.
