Supported hardware: XIAOMI BE10000 RC01 only.
Firmware base: OpenWrt 25.12.6 SNAPSHOT.
Linux kernel: 6.18.64.

> [!WARNING]
> Do not install this firmware on other Xiaomi BE10000 hardware revisions.
> Wireless hardware may differ between revisions.

# Release notes

BE10000-RC01-r0-0efcf8f

## Included changes

- Linux 6.18.64.
- Xiaomi BE10000 device support.
- Qualcomm PPE and EDMA donor integration.
- EDMA RX refill and IRQ distribution improvements.
- EDMA safe teardown safeguards.
- Aquantia PHY reset handling.
- QCA8084 PHY LED support.
- WAN PHY LED device-tree registration.
- Ethernet LED configuration and migration.
- Ambient RGB control.
- LuCI ambient lighting configuration.
- WAN connectivity indication.
- Correct firmware revision metadata.
- English-only factory LuCI configuration.
- Universal A/B installer I7.
- Managed sysupgrade J7.
- Procd managed-result protocol R8.
- Boottrial, boot health and diagnostic support.

## Static validation completed

- Kernel exported symbol comparison: 9618 unchanged.
- Kernel package closure: 72 packages.
- Rootfs kernel modules: 75.
- FIT component hashes: 8 checks.
- Factory UBI structure and payload compatibility.
- SquashFS and initramfs qualification.
- Historical critical component binding.
- Firmware confidentiality audit.
- Installer component and archive integrity.
- Production UBI verifier image check.

## Pending

- Final release package confidentiality audit.
- Short hardware qualification.
- Release checkpoint and publication approval.

## LED controller correction

- Fixed shell compatibility in the RGB and WAN controllers.
- Enabled WAN activity blinking using the netdev LED trigger.
- Preserved the existing WAN connectivity indication policy.
- Preserved kernel modules, device tree, NAND layout and A/B logic.
- Completed incremental firmware image qualification.
- LuCI defaults to English; Russian translations are not bundled.
- Integrated hardware qualification remains pending.

## Final hardware acceptance update

The integrated RC01 firmware passed inactive-slot installation from OpenWrt, NAND readback, first boot, explicit boot confirmation, RGB mode verification and WAN activity LED testing.
This update supersedes earlier pending hardware acceptance statements for those specific tests.
Automatic rollback and stock installation remain unqualified on hardware.
