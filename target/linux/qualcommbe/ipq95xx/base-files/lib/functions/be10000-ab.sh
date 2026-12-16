#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
#
# Xiaomi BE10000 A/B boot state helpers.
# Read-only validation and locked conditional ENV transactions.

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

    slot="$(fw_printenv --strict-config -n flag_boot_rootfs)" || {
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

# Read-only physical flash topology checks.

be10000_check_board() {
    local board

    board="$(cat /tmp/sysinfo/board_name)" || return 1

    [ "$board" = "xiaomi,be10000" ] || {
        be10000_ab_error "unsupported board: $board"
        return 1
    }
}

be10000_mtd_table() {
    cat /proc/mtd
}

be10000_mtd_index() {
    local name="$1"
    local table

    table="$(be10000_mtd_table)" || return 1

    printf '%s\n' "$table" | awk -v name="$name" '
        $1 ~ /^mtd[0-9]+:$/ &&
        $4 == "\"" name "\"" {
            idx = $1
            sub(/^mtd/, "", idx)
            sub(/:$/, "", idx)
            count++
        }
        END {
            if (count != 1)
                exit 1
            print idx
        }
    '
}

be10000_mtd_attr() {
    local idx="$1"
    local attr="$2"

    case "$idx" in
        ""|*[!0-9]*) return 1 ;;
    esac

    case "$attr" in
        name|size|erasesize|writesize|subpagesize|bad_blocks|type)
            ;;
        *) return 1 ;;
    esac

    cat "/sys/class/mtd/mtd${idx}/${attr}"
}

be10000_check_mtd_attr() {
    local idx="$1"
    local attr="$2"
    local expected="$3"
    local actual

    actual="$(be10000_mtd_attr "$idx" "$attr")" || {
        be10000_ab_error "cannot read mtd${idx}/${attr}"
        return 1
    }

    [ "$actual" = "$expected" ] || {
        be10000_ab_error "mtd${idx}/${attr}: expected $expected, got $actual"
        return 1
    }
}

be10000_check_slot_mtd() {
    local part idx

    part="$(be10000_slot_to_partition "$1")" || return 1
    idx="$(be10000_mtd_index "$part")" || return 1

    be10000_check_mtd_attr "$idx" name "$part" || return 1
    be10000_check_mtd_attr "$idx" size 62914560 || return 1
    be10000_check_mtd_attr "$idx" erasesize 131072 || return 1
    be10000_check_mtd_attr "$idx" type nand || return 1

    printf '%s\n' "$idx"
}

be10000_check_env_mtd() {
    local idx

    idx="$(be10000_mtd_index "0:appsblenv")" || return 1

    be10000_check_mtd_attr "$idx" name "0:appsblenv" || return 1
    be10000_check_mtd_attr "$idx" size 524288 || return 1
    be10000_check_mtd_attr "$idx" erasesize 131072 || return 1
    be10000_check_mtd_attr "$idx" type nand || return 1
    be10000_check_mtd_attr "$idx" bad_blocks 0 || return 1

    printf '%s\n' "$idx"
}

be10000_check_flash_layout() {
    local slot0 slot1 env

    be10000_check_board || return 1

    slot0="$(be10000_check_slot_mtd 0)" || return 1
    slot1="$(be10000_check_slot_mtd 1)" || return 1
    env="$(be10000_check_env_mtd)" || return 1

    [ "$slot0" != "$slot1" ] &&
    [ "$slot0" != "$env" ] &&
    [ "$slot1" != "$env" ] || {
        be10000_ab_error "MTD partition collision"
        return 1
    }
}

# Read-only UBI topology checks.

be10000_ubi_devices() (
    local d id found=0

    # Enumeration must work even when the caller uses set -f.
    set +f

    [ -d /sys/class/ubi ] || return 1

    for d in /sys/class/ubi/ubi*; do
        [ -d "$d" ] || continue

        id="${d##*/ubi}"

        case "$id" in
            ""|*[!0-9]*) continue ;;
        esac

        printf '%s\n' "$id"
        found=1
    done

    [ "$found" -eq 1 ]
)

be10000_ubi_mtd() {
    case "$1" in
        ""|*[!0-9]*) return 1 ;;
    esac

    cat "/sys/class/ubi/ubi${1}/mtd_num"
}

be10000_ubi_volume_name() {
    case "$1" in
        ""|*[!0-9]*) return 1 ;;
    esac

    case "$2" in
        ""|*[!0-9]*) return 1 ;;
    esac

    cat "/sys/class/ubi/ubi${1}_${2}/name"
}

be10000_check_ubi_layout() {
    local slot active inactive other
    local devices id mtd count=0 name

    slot="$1"

    other="$(be10000_other_slot "$slot")" || return 1

    active="$(be10000_check_slot_mtd "$slot")" || return 1
    inactive="$(be10000_check_slot_mtd "$other")" || return 1

    devices="$(be10000_ubi_devices)" || return 1

    [ -n "$devices" ] || {
        be10000_ab_error "no UBI devices"
        return 1
    }

    for id in $devices; do
        mtd="$(be10000_ubi_mtd "$id")" || return 1

        case "$mtd" in
            ""|*[!0-9]*) return 1 ;;
        esac

        if [ "$mtd" = "$inactive" ]; then
            be10000_ab_error "inactive slot attached to UBI"
            return 1
        fi

        if [ "$mtd" = "$active" ]; then
            [ "$id" = "0" ] || {
                be10000_ab_error "active slot is not ubi0"
                return 1
            }

            count=$((count + 1))
        fi
    done

    [ "$count" -eq 1 ] || {
        be10000_ab_error "active UBI mapping missing or ambiguous"
        return 1
    }

    name="$(be10000_ubi_volume_name 0 0)" || return 1
    [ "$name" = "kernel" ] || return 1

    name="$(be10000_ubi_volume_name 0 1)" || return 1
    [ "$name" = "rootfs" ] || return 1

    name="$(be10000_ubi_volume_name 0 2)" || return 1
    [ "$name" = "rootfs_data" ] || return 1
}

# Validate envtools configuration before reading ENV.

be10000_env_config() {
    cat /etc/fw_env.config
}

be10000_check_env_config() {
    local idx config

    idx="$(be10000_check_env_mtd)" || return 1
    config="$(be10000_env_config)" || return 1

    printf '%s\n' "$config" |
        awk -v dev="/dev/mtd${idx}" '
            /^[[:space:]]*#/ { next }
            NF == 0 { next }

            {
                count++

                if (NF != 5 ||
                    $1 != dev ||
                    $2 != "0x0" ||
                    $3 != "0x10000" ||
                    $4 != "0x20000" ||
                    $5 != "1")
                    invalid = 1
            }

            END {
                if (count != 1 || invalid)
                    exit 1
            }
        ' || {
            be10000_ab_error "unexpected fw_env.config"
            return 1
        }
}

be10000_check_boot_topology() {
    local slot env

    be10000_check_flash_layout || return 1
    be10000_check_env_config || return 1

    env="$(be10000_check_env_mtd)" || return 1
    be10000_check_mtd_node "$env" || return 1

    slot="$(be10000_active_slot_agreed)" || return 1

    be10000_check_ubi_layout "$slot" || return 1
    be10000_check_all_device_nodes || return 1
    be10000_check_mount_layout || return 1

    printf '%s\n' "$slot"
}

# Read-only mounted root filesystem validation.

be10000_mountinfo() {
    cat /proc/self/mountinfo
}

be10000_root_block_devnum() {
    cat /sys/class/block/ubiblock0_1/dev
}

be10000_check_mount_layout() {
    local mounts

    mounts="$(be10000_mountinfo)" || return 1

    printf '%s\n' "$mounts" |
        awk '
            $5 == "/" {
                root++

                for (sep = 7; sep <= NF && $sep != "-"; sep++);
                if (sep + 3 > NF) {
                    invalid = 1
                    next
                }

                if ($(sep + 1) ~ /^(tmpfs|ramfs|rootfs)$/ ||
                    $(sep + 2) == "overlayfs:/tmp/root")
                    invalid = 1

                n = split($6, options, ",")
                for (i = 1; i <= n; i++)
                    if (options[i] == "rw")
                        writable++
            }
            END {
                if (invalid || root != 1 || writable != 1)
                    exit 1
            }
        ' || {
        be10000_ab_error "invalid writable root mount"
        return 1
    }
}

# Read-only device node validation.

be10000_device_type() {
    local dev="$1"

    [ ! -L "$dev" ] || return 1

    if [ -c "$dev" ]; then
        printf '%s\n' char
    elif [ -b "$dev" ]; then
        printf '%s\n' block
    else
        return 1
    fi
}

be10000_device_hexnum() {
    busybox stat -c '%t:%T' "$1"
}

be10000_sysfs_devnum() {
    cat "$1"
}

be10000_hex_devnum_to_decimal() {
    local value="$1"
    local major minor

    printf '%s\n' "$value" |
        grep -qE '^[0-9a-fA-F]{1,8}:[0-9a-fA-F]{1,8}$' ||
        return 1

    major="${value%:*}"
    minor="${value#*:}"

    printf '%d:%d\n' "0x${major}" "0x${minor}"
}

be10000_check_device_node() {
    local dev="$1"
    local expected_type="$2"
    local sysfs="$3"
    local actual_type hexnum actual expected

    actual_type="$(be10000_device_type "$dev")" || {
        be10000_ab_error "invalid device node: $dev"
        return 1
    }

    [ "$actual_type" = "$expected_type" ] || {
        be10000_ab_error "unexpected device type: $dev"
        return 1
    }

    hexnum="$(be10000_device_hexnum "$dev")" || return 1

    actual="$(be10000_hex_devnum_to_decimal "$hexnum")" ||
        return 1

    expected="$(be10000_sysfs_devnum "$sysfs")" || return 1

    printf '%s\n' "$expected" |
        grep -qE '^[0-9]+:[0-9]+$' || return 1

    [ "$actual" = "$expected" ] || {
        be10000_ab_error "device number mismatch: $dev"
        return 1
    }
}

be10000_check_mtd_node() {
    local idx="$1"

    case "$idx" in
        ""|*[!0-9]*) return 1 ;;
    esac

    be10000_check_device_node \
        "/dev/mtd${idx}" char \
        "/sys/class/mtd/mtd${idx}/dev"
}

be10000_check_all_device_nodes() {
    local slot0 slot1 env vol

    slot0="$(be10000_check_slot_mtd 0)" || return 1
    slot1="$(be10000_check_slot_mtd 1)" || return 1
    env="$(be10000_check_env_mtd)" || return 1

    be10000_check_mtd_node "$slot0" || return 1
    be10000_check_mtd_node "$slot1" || return 1
    be10000_check_mtd_node "$env" || return 1

    for vol in 0 1 2; do
        be10000_check_device_node \
            "/dev/ubi0_${vol}" char \
            "/sys/class/ubi/ubi0_${vol}/dev" ||
            return 1
    done

    be10000_check_device_node \
        /dev/ubiblock0_1 block \
        /sys/class/block/ubiblock0_1/dev
}

# Classify boot state without modifying the environment.
#
# Arguments:
#   1: actual active slot
#   2: flag_boot_rootfs
#   3: flag_last_success
#   4: flag_boot_success
#   5: flag_ota_reboot
#
# Only known Xiaomi boot states are accepted.

be10000_classify_boot_state() {
    [ "$#" -eq 5 ] || return 1

    local active="$1"
    local boot="$2"
    local last="$3"
    local success="$4"
    local ota="$5"
    local value

    for value in "$active" "$boot" "$last" "$success" "$ota"
    do
        be10000_slot_valid "$value" || {
            be10000_ab_error "invalid boot state value"
            return 1
        }
    done

    [ "$active" = "$boot" ] || {
        be10000_ab_error "active slot and boot flag disagree"
        return 1
    }

    if [ "$active" = "$last" ]; then
        case "$success:$ota" in
            1:0)
                printf '%s\n' confirmed
                return 0
                ;;
            1:1)
                printf '%s\n' pending
                return 0
                ;;
            0:0)
                printf '%s\n' rollback_recovery
                return 0
                ;;
        esac
    else
        if [ "$success" = "0" ] &&
           [ "$ota" = "1" ]; then
            printf '%s\n' trial
            return 0
        fi
    fi

    be10000_ab_error "unsupported boot state"
    return 1
}

# Read and parse a single consistent snapshot of boot flags.
# Never evaluate environment contents as shell code.
#
# Output order:
# boot last success ota tries1 tries2

be10000_parse_boot_flags() {
    printf '%s\n' "$1" | awk '
        BEGIN {
            FS = "="

            keys[1] = "flag_boot_rootfs"
            keys[2] = "flag_last_success"
            keys[3] = "flag_boot_success"
            keys[4] = "flag_ota_reboot"
            keys[5] = "flag_try_sys1_failed"
            keys[6] = "flag_try_sys2_failed"

            for (i = 1; i <= 6; i++)
                allowed[keys[i]] = i
        }

        {
            if (NF != 2 || !($1 in allowed)) {
                invalid = 1
                next
            }

            idx = allowed[$1]

            if (++seen[idx] != 1)
                invalid = 1

            if (idx <= 4) {
                if ($2 !~ /^[01]$/)
                    invalid = 1
            } else {
                if ($2 !~ /^[0-6]$/)
                    invalid = 1
            }

            values[idx] = $2
        }

        END {
            for (i = 1; i <= 6; i++)
                if (seen[i] != 1)
                    invalid = 1

            if (invalid)
                exit 1

            printf "%s %s %s %s %s %s\n",
                values[1], values[2], values[3],
                values[4], values[5], values[6]
        }
    ' || {
        be10000_ab_error "invalid or incomplete boot flags"
        return 1
    }
}

be10000_read_boot_flags() {
    local env raw

    be10000_check_board || return 1
    be10000_check_env_config || return 1

    env="$(be10000_check_env_mtd)" || return 1
    be10000_check_mtd_node "$env" || return 1

    raw="$(fw_printenv --strict-config \
        flag_boot_rootfs \
        flag_last_success \
        flag_boot_success \
        flag_ota_reboot \
        flag_try_sys1_failed \
        flag_try_sys2_failed)" || {
            be10000_ab_error "cannot read boot flags"
            return 1
        }

    be10000_parse_boot_flags "$raw"
}

# Recovery is not trial confirmation.
# Accept only the observed first rollback counter pattern.
# The same strict policy is applied symmetrically to both slots.

be10000_check_rollback_recovery_policy() {
    [ "$#" -eq 7 ] || return 1

    local state

    state="$(be10000_classify_boot_state \
        "$1" "$2" "$3" "$4" "$5")" || return 1

    [ "$state" = "rollback_recovery" ] || {
        be10000_ab_error "recovery requires rollback state"
        return 1
    }

    [ "$6:$7" = "1:1" ] || {
        be10000_ab_error "unexpected rollback recovery counters"
        return 1
    }
}

# Strict DEV01 confirmation policy.
#
# Arguments:
#   active boot last success ota tries1 tries2
#
# Only the first trial boot may be confirmed.

be10000_check_confirm_policy() {
    [ "$#" -eq 7 ] || return 1

    local active="$1"
    local boot="$2"
    local last="$3"
    local success="$4"
    local ota="$5"
    local tries1="$6"
    local tries2="$7"
    local state

    state="$(be10000_classify_boot_state \
        "$active" "$boot" "$last" "$success" "$ota")" ||
        return 1

    [ "$state" = "trial" ] || {
        be10000_ab_error "confirmation requires trial state"
        return 1
    }

    case "$active:$tries1:$tries2" in
        0:1:0|1:0:1)
            return 0
            ;;
        *)
            be10000_ab_error "unexpected trial boot counters"
            return 1
            ;;
    esac
}

# Read-only confirmation preflight.
# Does not grant permission to write without transaction locking.

be10000_confirm_preflight() (
    local active flags

    set -f

    active="$(be10000_check_boot_topology)" || return 1
    flags="$(be10000_read_boot_flags)" || return 1

    set -- $flags

    [ "$#" -eq 6 ] || return 1

    be10000_check_confirm_policy "$active" "$@" ||
        return 1

    printf '%s %s\n' "$active" "$flags"
)

# Construct the conditional confirmation transaction.
# Output consists of six validated name/expected/new triples.
# This function never writes ENV.

be10000_confirm_transaction() {
    [ "$#" -eq 7 ] || return 1

    local active="$1"
    local boot="$2"
    local last="$3"
    local success="$4"
    local ota="$5"
    local tries1="$6"
    local tries2="$7"

    be10000_check_confirm_policy "$@" || return 1

    printf '%s %s %s\n' \
        flag_boot_rootfs "$boot" "$active" \
        flag_last_success "$last" "$active" \
        flag_boot_success "$success" 1 \
        flag_ota_reboot "$ota" 0 \
        flag_try_sys1_failed "$tries1" 0 \
        flag_try_sys2_failed "$tries2" 0
}

# Read-only preparation of the confirmation transaction.
# Revalidate the complete boot topology before constructing CAS.

be10000_prepare_confirmation() (
    local snapshot

    set -f

    snapshot="$(be10000_confirm_preflight)" || return 1

    set -- $snapshot

    [ "$#" -eq 7 ] || return 1

    be10000_confirm_transaction "$@"
)

# Serialize BE10000 confirmation and trial rollback operations.
#
# Lock ordering:
#   1. BE10000 A/B lock
#   2. Internal envtools lock
#
# Never unlink the lock file during normal operation.

be10000_ab_lock_path() {
    printf '%s\n' /var/lock/be10000-ab.lock
}

be10000_ab_locked() (
    local lock

    [ "$#" -gt 0 ] || return 1

    lock="$(be10000_ab_lock_path)" || return 1

    [ -n "$lock" ] || return 1

    [ ! -L "$lock" ] || {
        be10000_ab_error "invalid A/B lock symlink"
        return 1
    }

    umask 077

    exec 9>>"$lock" || {
        be10000_ab_error "cannot open A/B lock"
        return 1
    }

    flock -n -x 9 || {
        be10000_ab_error "another A/B operation is running"
        return 1
    }

    if [ -e /tmp/be10000-sysupgrade-pending ] ||
       [ -L /tmp/be10000-sysupgrade-pending ]; then
        be10000_ab_error "managed sysupgrade reservation exists"
        return 1
    fi

    "$@"
)

# Prevent automatic retries after an uncertain ENV transaction.
# The marker resides in RAM and survives until the next boot.

be10000_storage_marker_path() {
    printf '%s\n' /tmp/be10000-ab-storage-uncertain
}

be10000_check_storage_state() {
    local marker

    marker="$(be10000_storage_marker_path)" || return 1

    [ -n "$marker" ] || return 1

    if [ -e "$marker" ] || [ -L "$marker" ]; then
        be10000_ab_error "ENV storage state uncertain"
        return 1
    fi
}

# Internal confirmation operation.
# Must only be called while holding the BE10000 A/B lock.

be10000_confirm_locked() (
    local snapshot active expected actual marker transaction

    set -f
    umask 077

    be10000_check_storage_state || return 1

    if [ -e /tmp/be10000-extroot-restore-failed ] ||
       [ -L /tmp/be10000-extroot-restore-failed ]; then
        be10000_ab_error "Extroot restore failed"
        return 1
    fi

    if [ -e /tmp/be10000-rollback-pending ] ||
       [ -L /tmp/be10000-rollback-pending ]; then
        be10000_ab_error "rollback already requested"
        return 1
    fi

    snapshot="$(be10000_confirm_preflight)" || return 1

    set -- $snapshot
    [ "$#" -eq 7 ] || return 1

    active="$1"

    transaction="$(be10000_confirm_transaction "$@")" ||
        return 1

    expected="$active $active 1 0 0 0"

    set -- $transaction
    [ "$#" -eq 18 ] || return 1

    marker="$(be10000_storage_marker_path)" || return 1
    [ -n "$marker" ] || return 1

    # Create marker before attempting persistent storage.
    # Retain it on errors or interrupted confirmation.
    (
        set -C
        printf '%s\n' "confirmation in progress" > "$marker"
    ) || return 1

    if ! fw_setenv --strict-config --cas "$@"; then
        be10000_ab_error "CAS failed; automatic retry prohibited"
        return 1
    fi

    actual="$(be10000_read_boot_flags)" || {
        be10000_ab_error "cannot verify confirmed ENV"
        return 1
    }

    [ "$actual" = "$expected" ] || {
        be10000_ab_error "confirmed ENV readback mismatch"
        return 1
    }

    rm -f "$marker" || return 1

    printf '%s\n' "$active"
)

# Public confirmation entry point.

be10000_confirm_boot() {
    [ "$#" -eq 0 ] || return 1

    be10000_ab_locked be10000_confirm_locked
}

# Refresh the active counter after a healthy confirmed boot,
# or complete recovery of the previously successful slot.
# Confirm a validated trial after late-boot health checks.
# Reset both counters only for validated rollback recovery.
# Called only while holding the BE10000 A/B lock.

be10000_refresh_confirmed_locked() (
    local active flags state topology
    local boot last success ota tries1 tries2
    local expected marker actual result

    set -f
    umask 077

    be10000_check_storage_state || return 1

    for marker in \
        /tmp/be10000-rollback-pending \
        /tmp/.failsafe \
        /tmp/failsafe
    do
        [ ! -e "$marker" ] || return 1
        [ ! -L "$marker" ] || return 1
    done

    [ -z "${FAILSAFE:-}" ] || return 1
    [ -z "${INITRAMFS:-}" ] || return 1

    active="$(be10000_active_slot_cmdline)" || return 1
    flags="$(be10000_read_boot_flags)" || return 1

    set -- $flags
    [ "$#" -eq 6 ] || return 1

    boot="$1"
    last="$2"
    success="$3"
    ota="$4"
    tries1="$5"
    tries2="$6"

    state="$(be10000_classify_boot_state \
        "$active" "$boot" "$last" "$success" "$ota")" ||
        return 1

    case "$state" in
        trial)
            ;;
        pending)
            printf '%s\n' skipped
            return 0
            ;;
        confirmed)
            case "$active:$tries1:$tries2" in
                0:0:*|1:*:0)
                    printf '%s\n' unchanged
                    return 0
                    ;;
                0:1:*|1:*:1)
                    ;;
                *)
                    be10000_ab_error "unexpected confirmed boot counter"
                    return 1
                    ;;
            esac
            ;;
        rollback_recovery)
            be10000_check_rollback_recovery_policy \
                "$active" "$boot" "$last" "$success" "$ota" \
                "$tries1" "$tries2" || return 1
            ;;
        *)
            return 1
            ;;
    esac

    # Validate the boot slot independently of rootfs storage.

    topology="$(be10000_check_boot_topology)" || return 1
    [ "$topology" = "$active" ] || return 1

    # Minimum runtime service checks.

    pidof dropbear >/dev/null || return 1
    pidof netifd >/dev/null || return 1
    pidof ubusd >/dev/null || return 1

    # Confirm a healthy trial at late boot.
    if [ "$state" = "trial" ]; then
        local confirmed

        confirmed="$(be10000_confirm_locked)" ||
            return 1

        [ "$confirmed" = "$active" ] || return 1

        printf '%s\n' "confirmed_slot=$confirmed"
        return 0
    fi

    result=refreshed

    if [ "$state" = "rollback_recovery" ]; then
        expected="$active $active 1 0 0 0"
        result=recovered

        set -- \
            flag_boot_rootfs "$boot" "$boot" \
            flag_last_success "$last" "$last" \
            flag_boot_success "$success" 1 \
            flag_ota_reboot "$ota" "$ota" \
            flag_try_sys1_failed "$tries1" 0 \
            flag_try_sys2_failed "$tries2" 0
    else
        case "$active" in
        0)
            expected="$boot $last $success $ota 0 $tries2"

            set -- \
                flag_boot_rootfs "$boot" "$boot" \
                flag_last_success "$last" "$last" \
                flag_boot_success "$success" "$success" \
                flag_ota_reboot "$ota" "$ota" \
                flag_try_sys1_failed "$tries1" 0 \
                flag_try_sys2_failed "$tries2" "$tries2"
            ;;
        1)
            expected="$boot $last $success $ota $tries1 0"

            set -- \
                flag_boot_rootfs "$boot" "$boot" \
                flag_last_success "$last" "$last" \
                flag_boot_success "$success" "$success" \
                flag_ota_reboot "$ota" "$ota" \
                flag_try_sys1_failed "$tries1" "$tries1" \
                flag_try_sys2_failed "$tries2" 0
            ;;
        *)
            return 1
            ;;
        esac
    fi

    marker="$(be10000_storage_marker_path)" || return 1
    [ -n "$marker" ] || return 1

    (
        set -C
        printf '%s\n' "boothealth transaction in progress" > "$marker"
    ) || return 1

    if ! fw_setenv --strict-config --cas "$@"; then
        be10000_ab_error "boothealth CAS failed; retry prohibited"
        return 1
    fi

    actual="$(be10000_read_boot_flags)" || return 1

    [ "$actual" = "$expected" ] || {
        be10000_ab_error "boothealth ENV readback mismatch"
        return 1
    }

    rm -f "$marker" || return 1

    printf '%s\n' "$result"
)

be10000_refresh_confirmed_boot() {
    [ "$#" -eq 0 ] || return 1

    be10000_ab_locked be10000_refresh_confirmed_locked
}
