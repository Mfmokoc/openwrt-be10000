#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
#
# Xiaomi BE10000 A/B boot state helpers.
# Read-only functions. Never modify flash or environment.

be10000_ab_error() {
    printf 'BE10000 A/B: %s\n' "$*" >&2
    return 1
}

be10000_slot_valid() {
    case "$1" in
        0|1) return 0 ;;
        *) return 1 ;;
    esac
}

be10000_slot_to_partition() {
    case "$1" in
        0) printf '%s\n' rootfs ;;
        1) printf '%s\n' rootfs_1 ;;
        *) be10000_ab_error "invalid slot: $1" ;;
    esac
}

be10000_partition_to_slot() {
    case "$1" in
        rootfs)   printf '%s\n' 0 ;;
        rootfs_1) printf '%s\n' 1 ;;
        *) be10000_ab_error "invalid partition: $1" ;;
    esac
}

be10000_other_slot() {
    case "$1" in
        0) printf '%s\n' 1 ;;
        1) printf '%s\n' 0 ;;
        *) be10000_ab_error "invalid slot: $1" ;;
    esac
}

be10000_slot_from_cmdline() (
    local arg part count=0

    set -f

    for arg in $1; do
        case "$arg" in
            ubi.mtd=*)
                part="${arg#ubi.mtd=}"
                count=$((count + 1))
                ;;
        esac
    done

    [ "$count" -eq 1 ] || {
        be10000_ab_error "expected exactly one ubi.mtd argument"
        return 1
    }

    be10000_partition_to_slot "$part"
)

be10000_active_slot_cmdline() {
    local cmdline

    cmdline="$(cat /proc/cmdline)" || return 1

    be10000_slot_from_cmdline "$cmdline"
}

be10000_active_slot_env() {
    local slot

    slot="$(fw_printenv -n flag_boot_rootfs)" || {
        be10000_ab_error "cannot read flag_boot_rootfs"
        return 1
    }

    be10000_slot_valid "$slot" || {
        be10000_ab_error "invalid flag_boot_rootfs"
        return 1
    }

    printf '%s\n' "$slot"
}

be10000_active_slot_agreed() {
    local cmdslot envslot

    cmdslot="$(be10000_active_slot_cmdline)" || return 1
    envslot="$(be10000_active_slot_env)" || return 1

    [ "$cmdslot" = "$envslot" ] || {
        be10000_ab_error "CMDLINE and ENV disagree"
        return 1
    }

    printf '%s\n' "$cmdslot"
}
