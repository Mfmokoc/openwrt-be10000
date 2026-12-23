# XIAOMI BE10000 RC01 — Recovery and boot management

Firmware base: OpenWrt 25.12 SNAPSHOT
Linux kernel: 6.18.64

## A/B architecture

The project uses the existing two firmware slots.
Installation is designed to preserve the currently
working firmware while writing the inactive slot.

A successful installation does not by itself prove
that the newly installed firmware can boot.

## Automatic boot confirmation

RC03 automatically confirms a healthy trial boot.
Manual confirmation is not required.

Older RC01 firmware still requires manual confirmation
when booted in trial mode.

## Switching between firmware slots via SSH

The procedure switches to the alternate firmware slot
without rewriting either firmware partition.

| Slot | Firmware partition |
|---|---|
| 0 | rootfs (mtd24) |
| 1 | rootfs_1 (mtd25) |

Both slots must contain known bootable and compatible
firmware. The current boot must be confirmed.
No installation or upgrade may be in progress.
External storage must be compatible with the next firmware.

### Inspect the current state

    echo CHECK
    cat /etc/openwrt_release
    /usr/sbin/be10000-bootconfirm status
    cat /proc/cmdline

### Activate the alternate slot

The following command works in both directions:

    echo CHECK
    (
    set -e
    . /lib/functions/be10000-ab.sh

    switch_slot() {
        local active target marker

        be10000_check_board || return 1
        be10000_check_storage_state || return 1

        active="$(be10000_check_boot_topology)" || return 1

        case "$active" in
            0) target=1 ;;
            1) target=0 ;;
            *) return 1 ;;
        esac

        [ "$(be10000_read_boot_flags)" = \
            "$active $active 1 0 0 0" ] || return 1

        marker="$(be10000_storage_marker_path)" || return 1
        [ -n "$marker" ] || return 1

        (
            set -C
            echo "slot switch in progress" > "$marker"
        ) || return 1

        fw_setenv --strict-config --cas \
            flag_boot_rootfs "$active" "$active" \
            flag_last_success "$active" "$active" \
            flag_boot_success 1 1 \
            flag_ota_reboot 0 1 \
            flag_try_sys1_failed 0 0 \
            flag_try_sys2_failed 0 0 || return 1

        [ "$(be10000_read_boot_flags)" = \
            "$active $active 1 1 0 0" ] || return 1

        rm -f "$marker" || return 1

        echo "CURRENT_SLOT=$active"
        echo "NEXT_SLOT=$target"
        echo "SLOT_SWITCH=PASS"
    }

    be10000_ab_locked switch_slot
    )

Do not retry or reboot if activation fails.

After SLOT_SWITCH=PASS, reboot separately:

    echo CHECK
    reboot

### Verify the new active slot

Reconnect using the LAN address of the selected firmware.

    echo CHECK
    cat /etc/openwrt_release
    /usr/sbin/be10000-bootconfirm status

RC03 confirms the boot automatically.

If returning to older RC01 firmware in trial mode,
verify normal operation, then confirm before the deadline:

    echo CHECK
    /usr/sbin/be10000-bootconfirm check &&
        /usr/sbin/be10000-bootconfirm confirm

This compatibility step is not required by RC03.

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
