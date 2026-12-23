# BE10000 native sysupgrade

Current release: RC04, r0-fd8ca842.

Supported hardware: Xiaomi BE10000 RC01 only.

## Upgrade architecture

RC03 uses the native OpenWrt NAND sysupgrade framework
with BE10000-specific platform integration.

Native sysupgrade updates the currently active firmware
slot. The inactive firmware slot is not the upgrade target.

The factory installer and native sysupgrade are different
installation mechanisms. Their firmware images are not
interchangeable.

Preservation of the inactive slot does not guarantee
automatic rollback.

## Upgrade procedure

- Verify the hardware revision and current firmware.
- Download the release squashfs-sysupgrade.bin image.
- Verify its published SHA256 checksum.
- Back up important configuration and user data.
- Use the standard LuCI firmware upgrade interface.
- Retain configuration when upgrading a compatible
  existing installation.
- Do not bypass image compatibility checks.
- Allow the upgrade and subsequent initialization to
  complete without interrupting power.

## External storage and packages

RC03 supports sysupgrade with compatible external
overlay configurations and package recovery.

Kernel modules must match the new firmware ABI.
Use the signed repositories associated with the
running firmware revision.

Maintain independent backups of important data.
Do not disconnect mounted external storage.

## Qualification status

The final RC03 firmware successfully completed native
LuCI sysupgrade on Xiaomi BE10000 RC01 with active Extroot.

Runtime verification confirmed automatic boot confirmation,
active external overlay, active swap and successful
package recovery.

These results apply to the tested upgrade scenario.
Recovery from every possible storage or configuration
failure is not guaranteed.

RC03 automatically confirms a healthy firmware boot.
No manual boot confirmation command is required.

Never use force to bypass unresolved boot or storage
safety failures.

See KNOWN-ISSUES.md and RECOVERY.md for limitations.
