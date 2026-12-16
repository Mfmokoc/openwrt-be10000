PART_NAME=firmware
REQUIRE_IMAGE_METADATA=1

RAMFS_COPY_BIN='fw_printenv fw_setenv head'
RAMFS_COPY_DATA='/etc/fw_env.config /var/lock/fw_printenv.lock'

be10000_do_upgrade() {
    local image="$1"
    local arg slot part other

    for arg in $(cat /proc/cmdline); do
        case "$arg" in
            ubi.mtd=rootfs)   slot=0; part=rootfs ;;
            ubi.mtd=rootfs_1) slot=1; part=rootfs_1 ;;
        esac
    done

    [ -n "$part" ] || return 1
    [ -n "$(find_mtd_index "$part")" ] || return 1

    other=$((1 - slot))

    CI_UBIPART="$part"
    CI_KERNPART=kernel
    CI_ROOTPART=rootfs
    CI_SKIP_KERNEL_MTD=1
    UPGRADE_OPT_ADD_PROVISIONING=0

    echo "BE10000: upgrading slot $slot ($part)"
    echo "BE10000: preserving slot $other"

    sync

    cat > /tmp/be10000-upgrade.env <<ENV
flag_boot_rootfs $other
flag_last_success $other
flag_boot_success 1
flag_ota_reboot 0
flag_try_sys1_failed 0
flag_try_sys2_failed 0
ENV
    fw_setenv --strict-config -s /tmp/be10000-upgrade.env || return 1
    rm -f /tmp/be10000-upgrade.env

    nand_do_flash_file "$image" || return 1
    nand_do_restore_config || return 1

    sync

    cat > /tmp/be10000-upgrade.env <<ENV
flag_boot_rootfs $other
flag_last_success $other
flag_boot_success 1
flag_ota_reboot 1
flag_try_sys1_failed 0
flag_try_sys2_failed 0
ENV
    fw_setenv --strict-config -s /tmp/be10000-upgrade.env || return 1
    rm -f /tmp/be10000-upgrade.env

    echo "BE10000: sysupgrade completed"
}

platform_check_image() {
    case "$(board_name)" in
        xiaomi,be10000)
            /usr/sbin/be10000-ubi-verify check-sysupgrade "$1"
            ;;
        *)
            return 0
            ;;
    esac
}

platform_do_upgrade() {
    case "$(board_name)" in
        xiaomi,be10000)
            be10000_do_upgrade "$1" || {
                echo "BE10000: sysupgrade failed"
                sync
                reboot -f
                exit 1
            }
            ;;
        8devices,kiwi-dvk)
            CI_KERNPART="0:HLOS"
            CI_ROOTPART="rootfs"
            emmc_do_upgrade "$1"
            ;;
        *)
            default_do_upgrade "$1"
            ;;
    esac
}

platform_copy_config() {
    case "$(board_name)" in
        8devices,kiwi-dvk)
            emmc_copy_config
            ;;
    esac
}
