#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Xiaomi BE10000 A/B installer
# DEV-I-01: read-only slot discovery

be10000_install_error() {
    printf 'BE10000 INSTALL: %s\n' "$*" >&2
    return 1
}

be10000_install_detect_system() {
    local board model version

    board="$(cat /tmp/sysinfo/board_name)" || return 1

    case "$board" in
        xiaomi,be10000)
            [ -r /etc/openwrt_release ] || return 1

            command -v fw_printenv >/dev/null 2>&1 ||
                return 1

            printf '%s\n' openwrt
            ;;

        qcom,ipq9574-ap-al02-c4)
            version=/usr/share/xiaoqiang/xiaoqiang_version

            [ -r "$version" ] || return 1

            model="$(nvram get model)" || return 1
            [ "$model" = RC01 ] || return 1

            awk '
                $1 == "option" &&
                $2 == "HARDWARE" &&
                $3 == "\047RC01\047" { n++ }
                END { exit(n == 1 ? 0 : 1) }
            ' "$version" || return 1

            printf '%s\n' stock
            ;;

        *)
            be10000_install_error "unsupported board: $board"
            return 1
            ;;
    esac
}

be10000_install_slot_from_cmdline() (
    set -f
    local arg slot count

    slot=
    count=0

    for arg in $1; do
        case "$arg" in
            ubi.mtd=rootfs)
                slot=0
                count=$((count + 1))
                ;;
            ubi.mtd=rootfs_1)
                slot=1
                count=$((count + 1))
                ;;
        esac
    done

    [ "$count" -eq 1 ] || {
        be10000_install_error "missing or ambiguous NAND slot"
        return 1
    }

    printf '%s\n' "$slot"
)

be10000_install_other_slot() {
    case "$1" in
        0) printf '%s\n' 1 ;;
        1) printf '%s\n' 0 ;;
        *) return 1 ;;
    esac
}

be10000_install_slot_name() {
    case "$1" in
        0) printf '%s\n' rootfs ;;
        1) printf '%s\n' rootfs_1 ;;
        *) return 1 ;;
    esac
}

be10000_install_find_mtd() {
    local name

    name="$1"

    awk -v name="$name" '
        $4 == "\"" name "\"" {
            n++
            dev=$1
            sub(/:$/, "", dev)
        }
        END {
            if (n != 1 || dev !~ /^mtd[0-9]+$/)
                exit 1
            print dev
        }
    ' /proc/mtd
}

be10000_install_check_slot_mtd() {
    local slot name mtd path dev expected actual

    slot="$1"

    name="$(be10000_install_slot_name "$slot")" ||
        return 1

    mtd="$(be10000_install_find_mtd "$name")" ||
        return 1

    path="/sys/class/mtd/$mtd"
    dev="/dev/$mtd"

    [ -c "$dev" ] || return 1
    [ ! -L "$dev" ] || return 1

    [ "$(cat "$path/name")" = "$name" ] || return 1
    [ "$(cat "$path/type")" = nand ] || return 1
    [ "$(cat "$path/size")" = 62914560 ] || return 1
    [ "$(cat "$path/erasesize")" = 131072 ] || return 1
    [ "$(cat "$path/writesize")" = 2048 ] || return 1
    [ "$(cat "$path/subpagesize")" = 2048 ] || return 1
    [ "$(cat "$path/bad_blocks")" = 0 ] || return 1
    [ "$(cat "$path/flags")" = 0x400 ] || return 1

    expected="$(cat "$path/dev")" || return 1
    actual="$(stat -c '%t:%T' "$dev")" || return 1

    printf '%s\n' "$actual" |
        grep -qE '^[0-9a-fA-F]{1,8}:[0-9a-fA-F]{1,8}$' ||
        return 1

    actual="$(printf '%d:%d' \
        "0x${actual%:*}" "0x${actual#*:}")" || return 1

    [ "$actual" = "$expected" ] || return 1

    printf '%s\n' "$mtd"
}

be10000_install_read_flags() {
    local system key value result

    system="$1"
    result=

    case "$system" in
        stock)
            for key in \
                flag_boot_rootfs \
                flag_last_success \
                flag_boot_success \
                flag_ota_reboot \
                flag_try_sys1_failed \
                flag_try_sys2_failed
            do
                value="$(nvram get "$key")" || return 1

                case "$value" in
                    ''|*[!0-9]*) return 1 ;;
                esac

                result="${result}${result:+ }${value}"
            done

            printf '%s\n' "$result"
            ;;

        openwrt)
            (
                . /lib/functions/be10000-ab.sh || exit 1
                be10000_read_boot_flags
            )
            ;;

        *)
            return 1
            ;;
    esac
}

be10000_install_check_confirmed() {
    local active flags

    active="$1"
    flags="$2"

    case "$active:$flags" in
        "0:0 0 1 0 0 0"|"1:1 1 1 0 0 0")
            return 0
            ;;
        *)
            be10000_install_error \
                "boot state is not confirmed and idle"
            return 1
            ;;
    esac
}

be10000_install_ubi_for_mtd() (
    set +f
    local mtd path number count found

    mtd="$1"
    number="${mtd#mtd}"
    count=0
    found=

    case "$number" in
        ''|*[!0-9]*) return 2 ;;
    esac

    [ "$mtd" = "mtd$number" ] || return 2
    [ -d /sys/class/ubi ] || return 2
    [ -r /sys/class/ubi ] || return 2
    [ -x /sys/class/ubi ] || return 2

    for path in /sys/class/ubi/ubi[0-9]*; do
        [ -d "$path" ] || continue

        case "${path##*/ubi}" in
            ''|*[!0-9]*) continue ;;
        esac

        mtd="$(cat "$path/mtd_num")" || return 2

        case "$mtd" in
            ''|*[!0-9]*) return 2 ;;
        esac

        if [ "$mtd" = "$number" ]; then
            found="${path##*/}"
            count=$((count + 1))
        fi
    done

    case "$count" in
        0) return 1 ;;
        1) printf '%s\n' "$found" ;;
        *) return 2 ;;
    esac
)

be10000_install_check_ubi() {
    local active target ubi rc

    active="$1"
    target="$2"

    [ "$active" != "$target" ] || return 1

    ubi="$(be10000_install_ubi_for_mtd "$active")" || {
        be10000_install_error "active MTD has no unique UBI"
        return 1
    }

    if be10000_install_ubi_for_mtd "$target" >/dev/null; then
        be10000_install_error "target MTD is attached to UBI"
        return 1
    else
        rc=$?

        [ "$rc" -eq 1 ] || {
            be10000_install_error "uncertain UBI topology"
            return 1
        }
    fi

    printf '%s\n' "$ubi"
}

be10000_install_check_env_mtd() {
    local mtd path dev expected actual name

    mtd="$(awk '
        $1 ~ /^mtd[0-9]+:$/ &&
        tolower($4) == "\"0:appsblenv\"" {
            n++
            dev=$1
            sub(/:$/, "", dev)
        }
        END {
            if (n != 1)
                exit 1
            print dev
        }
    ' /proc/mtd)" || return 1

    path="/sys/class/mtd/$mtd"
    dev="/dev/$mtd"

    name="$(cat "$path/name")" || return 1

    case "$name" in
        0:APPSBLENV|0:appsblenv) ;;
        *) return 1 ;;
    esac

    [ -c "$dev" ] || return 1
    [ ! -L "$dev" ] || return 1

    [ "$(cat "$path/type")" = nand ] || return 1
    [ "$(cat "$path/size")" = 524288 ] || return 1
    [ "$(cat "$path/erasesize")" = 131072 ] || return 1
    [ "$(cat "$path/writesize")" = 2048 ] || return 1
    [ "$(cat "$path/subpagesize")" = 2048 ] || return 1
    [ "$(cat "$path/bad_blocks")" = 0 ] || return 1
    [ "$(cat "$path/flags")" = 0x400 ] || return 1

    expected="$(cat "$path/dev")" || return 1
    actual="$(stat -c '%t:%T' "$dev")" || return 1

    printf '%s\n' "$actual" |
        grep -qE '^[0-9a-fA-F]{1,8}:[0-9a-fA-F]{1,8}$' ||
        return 1

    actual="$(printf '%d:%d' \
        "0x${actual%:*}" "0x${actual#*:}")" || return 1

    [ "$actual" = "$expected" ] || return 1

    printf '%s\n' "$mtd"
}

be10000_install_check_stock_topology() {
    local active ubi rootdev rootblock rootmtd rootpath
    local slot0 slot1 parent0 parent1 bytes count
    local path

    active="$1"
    ubi="$2"

    [ "$ubi" = ubi0 ] || return 1

    [ "$(cat /sys/class/ubi/ubi0/mtd_num)" = "${active#mtd}" ] ||
        return 1

    [ "$(cat /sys/class/ubi/ubi0_0/name)" = kernel ] ||
        return 1

    [ "$(cat /sys/class/ubi/ubi0_1/name)" = ubi_rootfs ] ||
        return 1

    slot0="$(be10000_install_check_slot_mtd 0)" ||
        return 1

    slot1="$(be10000_install_check_slot_mtd 1)" ||
        return 1

    [ "$(cat "/sys/class/mtd/$slot0/offset")" = 24641536 ] ||
        return 1

    [ "$(cat "/sys/class/mtd/$slot1/offset")" = 87556096 ] ||
        return 1

    parent0="$(readlink -f "/sys/class/mtd/$slot0/device")" ||
        return 1

    parent1="$(readlink -f "/sys/class/mtd/$slot1/device")" ||
        return 1

    [ -d "$parent0" ] || return 1
    [ "$parent0" = "$parent1" ] || return 1

    rootdev="$(awk '
        $5 == "/" {
            n++
            sep=0

            for (i=7; i<=NF; i++)
                if ($i == "-") {
                    sep=i
                    break
                }

            if (!sep || $(sep+1) != "squashfs" ||
                $(sep+3) != "ro" || $4 != "/")
                bad=1

            dev=$3
        }

        END {
            if (bad || n != 1 ||
                dev !~ /^[0-9]+:[0-9]+$/)
                exit 1

            print dev
        }
    ' /proc/self/mountinfo)" || return 1

    rootblock="$(readlink -f "/sys/dev/block/$rootdev")" ||
        return 1

    [ -d "$rootblock" ] || return 1

    rootmtd="$(be10000_install_find_mtd ubi_rootfs)" ||
        return 1

    rootpath="/sys/class/mtd/$rootmtd"

    [ "${rootblock##*/}" = "mtdblock${rootmtd#mtd}" ] ||
        return 1

    [ "$(readlink -f "$rootpath")" = "${rootblock%/*}" ] ||
        return 1

    [ "$(cat "$rootblock/dev")" = "$rootdev" ] ||
        return 1

    [ "$(cat "$rootpath/name")" = ubi_rootfs ] ||
        return 1

    [ "$(cat "$rootpath/type")" = ubi ] ||
        return 1

    bytes="$(cat /sys/class/ubi/ubi0_1/data_bytes)" ||
        return 1

    case "$bytes" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$bytes" -gt 0 ] || return 1
    [ "$bytes" -le 62914560 ] || return 1

    [ "$(cat "$rootpath/size")" = "$bytes" ] ||
        return 1

    [ "$(cat /sys/class/ubi/ubi0_1/usable_eb_size)" = 126976 ] ||
        return 1

    # Require exactly one UBI volume named ubi_rootfs.
    count="$(
        set +f
        n=0

        for path in /sys/class/ubi/ubi*_*/name; do
            [ -r "$path" ] || exit 1

            name="$(cat "$path")" || exit 1

            if [ "$name" = ubi_rootfs ]; then
                n=$((n + 1))
            fi
        done

        printf '%s\n' "$n"
    )" || return 1

    [ "$count" = 1 ] || return 1
}

be10000_install_check_markers() {
    local marker

    for marker in \
        /tmp/be10000-ab-storage-uncertain \
        /tmp/be10000-rollback-pending \
        /tmp/.failsafe \
        /tmp/failsafe
    do
        [ ! -e "$marker" ] || return 1
        [ ! -L "$marker" ] || return 1
    done

    [ -z "${FAILSAFE:-}" ] || return 1
    [ -z "${INITRAMFS:-}" ] || return 1
}

be10000_install_preflight_locked() (
    local system cmdline active target
    local active_mtd target_mtd env_mtd
    local flags ubi topology

    [ "$(id -u)" = 0 ] || return 1

    be10000_install_check_markers || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    cmdline="$(cat /proc/cmdline)" || return 1

    active="$(be10000_install_slot_from_cmdline \
        "$cmdline")" || return 1

    target="$(be10000_install_other_slot "$active")" ||
        return 1

    active_mtd="$(be10000_install_check_slot_mtd "$active")" ||
        return 1

    target_mtd="$(be10000_install_check_slot_mtd "$target")" ||
        return 1

    env_mtd="$(be10000_install_check_env_mtd)" ||
        return 1

    [ "$active_mtd" != "$target_mtd" ] || return 1
    [ "$active_mtd" != "$env_mtd" ] || return 1
    [ "$target_mtd" != "$env_mtd" ] || return 1

    ubi="$(be10000_install_check_ubi \
        "$active_mtd" "$target_mtd")" || return 1

    case "$system" in
        stock)
            be10000_install_check_stock_topology \
                "$active_mtd" "$ubi" || return 1
            ;;

        openwrt)
            . /lib/functions/be10000-ab.sh || return 1

            be10000_check_storage_state || return 1

            topology="$(be10000_check_boot_topology)" ||
                return 1

            [ "$topology" = "$active" ] || return 1
            ;;

        *)
            return 1
            ;;
    esac

    flags="$(be10000_install_read_flags "$system")" ||
        return 1

    be10000_install_check_confirmed "$active" "$flags" ||
        return 1

    printf 'SYSTEM=%s\n' "$system"
    printf 'ACTIVE_SLOT=%s\n' "$active"
    printf 'TARGET_SLOT=%s\n' "$target"
    printf 'ACTIVE_MTD=%s\n' "$active_mtd"
    printf 'TARGET_MTD=%s\n' "$target_mtd"
    printf 'ENV_MTD=%s\n' "$env_mtd"
    printf 'ACTIVE_UBI=%s\n' "$ubi"
    printf 'BOOT_FLAGS=%s\n' "$flags"
    printf 'PREFLIGHT=PASS\n'
)

be10000_install_preflight() (
    local system lock

    system="$(be10000_install_detect_system)" ||
        return 1

    case "$system" in
        openwrt)
            . /lib/functions/be10000-ab.sh || return 1

            be10000_ab_locked \
                be10000_install_preflight_locked
            ;;

        stock)
            lock=/var/lock/be10000-ab.lock

            [ -d /var/lock ] || return 1
            [ ! -L "$lock" ] || return 1

            umask 077

            exec 9>>"$lock" || return 1
            flock -n -x 9 || return 1

            be10000_install_preflight_locked
            ;;

        *)
            return 1
            ;;
    esac
)
