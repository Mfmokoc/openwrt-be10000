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
        case "${path##*/ubi}" in
            ''|*[!0-9]*) continue ;;
        esac

        [ -d "$path" ] || return 2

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
    local bytes count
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


# Validate the physical NAND layout for both STOCK and OpenWrt.
# MTD indices are discovered dynamically.

be10000_install_check_physical_layout() (
    set +f

    local slot0 slot1 parent0 parent1
    local target target_path target_offset target_end
    local path name type parent offset size end
    local found

    target="$1"

    slot0="$(be10000_install_check_slot_mtd 0)" ||
        return 1

    slot1="$(be10000_install_check_slot_mtd 1)" ||
        return 1

    [ "$slot0" != "$slot1" ] || return 1

    case "$target" in
        "$slot0"|"$slot1") ;;
        *) return 1 ;;
    esac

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

    target_path="/sys/class/mtd/$target"

    target_offset="$(cat "$target_path/offset")" ||
        return 1

    target_end=$((target_offset + 62914560))

    found=0

    for path in /sys/class/mtd/mtd[0-9]*; do
        name="${path##*/}"

        case "${name#mtd}" in
            ''|*[!0-9]*) continue ;;
        esac

        [ -d "$path" ] || return 1

        type="$(cat "$path/type")" || return 1

        case "$type" in
            ubi)
                continue
                ;;
            nand)
                ;;
            *)
                continue
                ;;
        esac

        parent="$(readlink -f "$path/device")" ||
            return 1

        [ -d "$parent" ] || return 1

        [ "$parent" = "$parent0" ] || continue

        offset="$(cat "$path/offset")" || return 1
        size="$(cat "$path/size")" || return 1

        case "$offset" in
            ''|*[!0-9]*) return 1 ;;
        esac

        case "$size" in
            ''|*[!0-9]*) return 1 ;;
        esac

        [ "$offset" -le 268435456 ] || return 1
        [ "$size" -gt 0 ] || return 1
        [ "$size" -le 268435456 ] || return 1

        [ "$((offset % 131072))" -eq 0 ] ||
            return 1

        [ "$((size % 131072))" -eq 0 ] ||
            return 1

        end=$((offset + size))

        [ "$end" -le 268435456 ] || return 1

        if [ "$name" = "$target" ]; then
            found=$((found + 1))
            continue
        fi

        if [ "$offset" -lt "$target_end" ] &&
           [ "$end" -gt "$target_offset" ]; then
            be10000_install_error \
                "target overlaps physical MTD $name"
            return 1
        fi
    done

    [ "$found" -eq 1 ] || return 1
)


# Validate the decimal device number of a device node.
# stat -L also supports procfs file descriptor links.

be10000_install_devnum() {
    local actual

    actual="$(stat -L -c '%t:%T' "$1")" ||
        return 1

    printf '%s\n' "$actual" |
        grep -qE '^[0-9a-fA-F]{1,8}:[0-9a-fA-F]{1,8}$' ||
        return 1

    printf '%d:%d\n' \
        "0x${actual%:*}" "0x${actual#*:}"
}

# Reject observable consumers of the target MTD.
# This is a snapshot, not a kernel-enforced exclusive claim.


# Ignore only processes that are gone or confirmed dead.
# Unknown process state must not bypass safety checks.

be10000_install_process_gone() {
    local proc state

    proc="$1"

    [ -d "$proc" ] || return 0

    state="$(awk '
        $1 == "State:" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ' "$proc/status" 2>/dev/null)" || {
        [ ! -d "$proc" ]
        return $?
    }

    case "$state" in
        Z|X|x) return 0 ;;
        *) return 1 ;;
    esac
}

be10000_install_check_target_unused() (
    set +f

    local target number path block node
    local blocknum charnum ronum
    local major minor expected
    local holder proc fd actual
    local swap rest rc mountinfo

    target="$1"
    number="${target#mtd}"

    case "$number" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$target" = "mtd$number" ] || return 1

    path="/sys/class/mtd/$target"
    block="/sys/class/block/mtdblock$number"
    node="/dev/mtdblock$number"

    [ -d "$path" ] || return 1
    [ -d "$block" ] || return 1

    [ -b "$node" ] || return 1
    [ ! -L "$node" ] || return 1

    [ -c "/dev/${target}ro" ] || return 1
    [ ! -L "/dev/${target}ro" ] || return 1

    expected="$(readlink -f "$path")" || return 1
    actual="$(readlink -f "$block")" || return 1

    [ "$actual" = "$expected/mtdblock$number" ] ||
        return 1

    blocknum="$(cat "$block/dev")" || return 1
    actual="$(be10000_install_devnum "$node")" ||
        return 1

    [ "$actual" = "$blocknum" ] || return 1

    charnum="$(cat "$path/dev")" || return 1

    printf '%s\n' "$charnum" |
        grep -qE '^[0-9]+:[0-9]+$' ||
        return 1

    major="${charnum%:*}"
    minor="${charnum#*:}"

    ronum="$major:$((minor + 1))"

    actual="$(be10000_install_devnum \
        "/dev/${target}ro")" || return 1

    [ "$actual" = "$ronum" ] || return 1

    # Reject device mapper and other kernel block holders.

    [ -d "$block/holders" ] || return 1
    [ -r "$block/holders" ] || return 1
    [ -x "$block/holders" ] || return 1

    for holder in "$block/holders/"*; do
        if [ -e "$holder" ] || [ -L "$holder" ]; then
            be10000_install_error \
                "target block device has a holder"
            return 1
        fi
    done

    # Read mountinfo separately from parsing.
    # A read failure is not equivalent to no matching mount.

    for proc in /proc/[0-9]*; do
        [ -d "$proc" ] || continue

        if be10000_install_process_gone "$proc"; then
            continue
        fi

        if ! mountinfo="$(cat "$proc/mountinfo" 2>/dev/null)"; then
            if be10000_install_process_gone "$proc"; then
                continue
            fi

            be10000_install_error \
                "cannot read mountinfo: $proc"
            return 1
        fi

        if [ -z "$mountinfo" ]; then
            if be10000_install_process_gone "$proc"; then
                continue
            fi

            # Kernel threads have no userspace mount
            # namespace. Require explicit evidence.

            if [ ! -e "$proc/ns/mnt" ] &&
               [ ! -e "$proc/exe" ] &&
               [ -r "$proc/cmdline" ] &&
               [ -z "$(cat "$proc/cmdline" 2>/dev/null)" ]; then

                # Confirm PF_KTHREAD (0x00200000)
                # using field 9 of /proc/PID/stat.
                if awk '
                    {
                        sub(/^.*\) /, "")
                        if (NF < 7)
                            exit 1
                        flags=$7
                        if (flags !~ /^[0-9]+$/)
                            exit 1
                        exit(int(flags / 2097152) % 2 ? 0 : 1)
                    }
                ' "$proc/stat" 2>/dev/null; then
                    continue
                fi
            fi

            be10000_install_error \
                "empty mountinfo: $proc"
            return 1
        fi

        if printf '%s\n' "$mountinfo" | awk -v dev="$blocknum" '
            NF < 10 || $3 !~ /^[0-9]+:[0-9]+$/ {
                invalid=1
            }
            $3 == dev { found=1 }
            END {
                if (invalid)
                    exit 2
                exit(found ? 10 : 0)
            }
        '; then
            :
        else
            rc=$?

            if [ "$rc" -eq 10 ]; then
                be10000_install_error \
                    "target mounted in $proc"
            else
                be10000_install_error \
                    "mountinfo parsing failed: $proc"
            fi

            return 1
        fi
    done

    # Check swap block devices by device number.

    [ -r /proc/swaps ] || return 1

    while read -r swap rest; do
        case "$swap" in
            Filename|'') continue ;;
        esac

        if [ -b "$swap" ]; then
            actual="$(be10000_install_devnum "$swap")" ||
                return 1

            if [ "$actual" = "$blocknum" ]; then
                be10000_install_error \
                    "target used as swap"
                return 1
            fi
        fi
    done < /proc/swaps

    # Detect open character/block devices by device number,
    # including aliases and renamed device nodes.

    for proc in /proc/[0-9]*; do
        [ -d "$proc" ] || continue

        if [ ! -r "$proc/fd" ] ||
           [ ! -x "$proc/fd" ]; then
            [ ! -d "$proc" ] && continue
            return 1
        fi

        for fd in "$proc/fd/"*; do
            [ -L "$fd" ] || continue

            if [ -c "$fd" ]; then
                actual="$(be10000_install_devnum "$fd")" ||
                    return 1

                case "$actual" in
                    "$charnum"|"$ronum")
                        be10000_install_error \
                            "target MTD opened by $fd"
                        return 1
                        ;;
                esac

            elif [ -b "$fd" ]; then
                actual="$(be10000_install_devnum "$fd")" ||
                    return 1

                if [ "$actual" = "$blocknum" ]; then
                    be10000_install_error \
                        "target block device opened by $fd"
                    return 1
                fi
            fi
        done
    done

    [ "$(cat "$path/bad_blocks")" = 0 ] ||
        return 1

    [ "$(cat "$path/ecc_failures")" = 0 ] ||
        return 1
)


# Portable SHA256 for STOCK and OpenWrt.

be10000_install_sha256() {
    local output hash

    [ "$#" -eq 1 ] || return 1

    if command -v sha256sum >/dev/null 2>&1; then
        if [ "$1" = "-" ]; then
            output="$(sha256sum)" || return 1
        else
            output="$(sha256sum "$1")" || return 1
        fi

        hash="${output%% *}"

    elif command -v openssl >/dev/null 2>&1; then
        if [ "$1" = "-" ]; then
            output="$(openssl dgst -sha256)" ||
                return 1
        else
            output="$(openssl dgst -sha256 "$1")" ||
                return 1
        fi

        hash="${output##* }"
    else
        return 1
    fi

    printf '%s\n' "$hash" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    printf '%s\n' "$hash"
}

be10000_install_check_ram_tmp() {
    local free

    [ -d /tmp ] || return 1
    [ ! -L /tmp ] || return 1

    awk '
        $5 == "/tmp" {
            n++
            sep=0

            for (i=7; i<=NF; i++)
                if ($i == "-") {
                    sep=i
                    break
                }

            if (!sep || $(sep+1) != "tmpfs" ||
                $4 != "/")
                bad=1

            if ($6 !~ /(^|,)rw(,|$)/)
                bad=1
        }
        END {
            exit(n == 1 && !bad ? 0 : 1)
        }
    ' /proc/self/mountinfo || return 1

    free="$(df -k /tmp | awk 'END {print $4}')" ||
        return 1

    case "$free" in
        ''|*[!0-9]*) return 1 ;;
    esac

    # Reserve room for image, full NAND readback,
    # verifier and temporary processing.
    [ "$free" -ge 262144 ] || {
        be10000_install_error \
            "insufficient RAM workspace capacity"
        return 1
    }
}

# Create private RAM directory containing verified copies.
# Caller owns cleanup after successful preparation.


# Remove only the two known workspace files.
# Do not recursively remove unexpected contents.

be10000_install_cleanup_workspace() {
    local work

    [ "$#" -eq 1 ] || return 1

    work="$1"

    case "$work" in
        /tmp/be10000-install.*) ;;
        *) return 1 ;;
    esac

    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] || return 1
    [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u' "$work")" = 0 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    rm -f "$work/factory.ubi" \
        "$work/be10000-ubi-verify" \
        "$work/be10000-sealed-exec" \
        "$work/be10000-install.sh" \
        "$work/readback.bin" \
        "$work/be10000-env-verify" \
        "$work/env-before.bin" \
        "$work/env-after.bin" || return 1

    rmdir "$work" || return 1

    [ ! -e "$work" ] && [ ! -L "$work" ]
}

be10000_install_fill_workspace() {
    local work image expected verifier verifier_sha actual

    [ "$#" -eq 5 ] || return 1

    work="$1"
    image="$2"
    expected="$3"
    verifier="$4"
    verifier_sha="$5"

    chmod 700 "$work" || return 1

    cp "$image" "$work/factory.ubi" || return 1

    cp "$verifier" "$work/be10000-ubi-verify" ||
        return 1

    chmod 400 "$work/factory.ubi" || return 1

    chmod 500 "$work/be10000-ubi-verify" ||
        return 1

    actual="$(be10000_install_sha256 \
        "$work/factory.ubi")" || return 1

    [ "$actual" = "$expected" ] || {
        be10000_install_error \
            "workspace image SHA256 mismatch"
        return 1
    }

    actual="$(be10000_install_sha256 \
        "$work/be10000-ubi-verify")" || return 1

    [ "$actual" = "$verifier_sha" ] || {
        be10000_install_error \
            "workspace verifier SHA256 mismatch"
        return 1
    }

    "$work/be10000-ubi-verify" \
        check "$work/factory.ubi" >&2 ||
        return 1

    # Verify the exact copy after payload validation.

    actual="$(be10000_install_sha256 \
        "$work/factory.ubi")" || return 1

    [ "$actual" = "$expected" ] || return 1

    return 0
}

be10000_install_prepare_workspace() (
    local image expected verifier verifier_sha
    local actual size work source

    [ "$#" -eq 4 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    umask 077

    image="$1"
    expected="$2"
    verifier="$3"
    verifier_sha="$4"

    for actual in "$expected" "$verifier_sha"; do
        printf '%s\n' "$actual" |
            grep -qE '^[0-9a-f]{64}$' ||
            return 1
    done

    # Only regular files located directly in /tmp.
    # No external storage, devices, pipes or symlinks.

    for source in "$image" "$verifier"; do
        [ "${source%/*}" = /tmp ] || return 1
        [ -f "$source" ] || return 1
        [ ! -L "$source" ] || return 1

        [ "$(readlink -f "$source")" = "$source" ] ||
            return 1

        [ "$(stat -c '%d' "$source")" = "$(stat -c '%d' /tmp)" ] ||
            return 1
    done

    size="$(stat -c '%s' "$image")" || return 1

    case "$size" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$size" -gt 0 ] || return 1
    [ "$size" -le 62914560 ] || return 1
    [ "$((size % 131072))" -eq 0 ] || return 1

    size="$(stat -c '%s' "$verifier")" || return 1

    case "$size" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$size" -gt 0 ] || return 1
    [ "$size" -le 1048576 ] || return 1

    be10000_install_check_ram_tmp || return 1

    work="$(mktemp -d /tmp/be10000-install.XXXXXX)" ||
        return 1

    trap '
        be10000_install_cleanup_workspace "$work"
        exit 1
    ' HUP INT TERM

    if be10000_install_fill_workspace \
        "$work" "$image" "$expected" \
        "$verifier" "$verifier_sha"
    then
        trap - HUP INT TERM
        printf '%s\n' "$work"
        return 0
    fi

    trap - HUP INT TERM

    if ! be10000_install_cleanup_workspace "$work"; then
        be10000_install_error \
            "workspace cleanup failed: $work"
    fi

    return 1
)


# STOCK OTA observation guard.
# This does not acquire Xiaomi's internal OTA lock.
# An isolated maintenance window is required for writing.

be10000_install_check_stock_ota() (
    set +f

    local marker proc name args

    for marker in \
        /tmp/pid_xxxx \
        /tmp/ota_predownload_pid \
        /tmp/system_upgrade \
        /tmp/sysupgrade \
        /tmp/bootconfig_update_needed
    do
        if [ -e "$marker" ] || [ -L "$marker" ]; then
            be10000_install_error \
                "stock OTA marker present: $marker"
            return 1
        fi
    done

    for proc in /proc/[0-9]*; do
        [ -d "$proc" ] || continue

        if be10000_install_process_gone "$proc"; then
            continue
        fi

        if ! name="$(cat "$proc/comm" 2>/dev/null)"; then
            if be10000_install_process_gone "$proc"; then
                continue
            fi

            be10000_install_error \
                "cannot inspect process: $proc"
            return 1
        fi

        case "$name" in
            flash.sh|flash_check.sh|sysupgrade|upgraded|\
            ubiformat|ubiattach|ubidetach|nandwrite|\
            mtd|otapredownload|checkupgrade*)
                be10000_install_error \
                    "conflicting process: $proc $name"
                return 1
                ;;
        esac

        if ! args="$(tr '\000' '\n' \
            2>/dev/null < "$proc/cmdline")"; then

            if be10000_install_process_gone "$proc"; then
                continue
            fi

            be10000_install_error \
                "cannot inspect process arguments: $proc"
            return 1
        fi

        if printf '%s\n' "$args" | grep -Eq \
            '(^|/)(flash\.sh|flash_check\.sh|sysupgrade|upgraded|otapredownload|checkupgrade\.lua|ubiformat|ubiattach|ubidetach|nandwrite|mtd)$'
        then
            be10000_install_error \
                "conflicting process arguments: $proc"
            return 1
        fi
    done

    return 0
)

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

    be10000_install_check_physical_layout "$target_mtd" ||
        return 1

    ubi="$(be10000_install_check_ubi \
        "$active_mtd" "$target_mtd")" || return 1

    be10000_install_check_target_unused "$target_mtd" ||
        return 1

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

            [ ! -e /tmp/be10000-sysupgrade-pending ] || return 1
            [ ! -L /tmp/be10000-sysupgrade-pending ] || return 1

            be10000_install_preflight_locked
            ;;

        *)
            return 1
            ;;
    esac
)


# Check upgrade conflicts appropriate to the running system.

be10000_install_check_upgrade_idle() {
    case "$1" in
        stock)
            be10000_install_check_stock_ota
            ;;
        openwrt)
            # Known conflicting flash processes and markers
            # are also rejected on OpenWrt.
            be10000_install_check_stock_ota
            ;;
        *)
            return 1
            ;;
    esac
}

# Consume the pinned image without writing any MTD.
# Only the explicitly supported dry-run mode is accepted.


# Validate the intended write target against a fresh
# locked preflight and the original transaction state.
# This function does not modify NAND.

be10000_install_check_write_target() (
    local system state current target slot expected actual

    [ "$#" -eq 2 ] || return 1

    system="$1"
    state="$2"

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || {
        be10000_install_error \
            "write target state changed"
        return 1
    }

    target="$(printf '%s\n' "$current" |
        awk -F= '
            $1 == "TARGET_MTD" {
                print $2
                n++
            }
            END {
                if (n != 1)
                    exit 1
            }
        ')" || return 1

    slot="$(printf '%s\n' "$current" |
        awk -F= '
            $1 == "TARGET_SLOT" {
                print $2
                n++
            }
            END {
                if (n != 1)
                    exit 1
            }
        ')" || return 1

    case "$slot" in
        0|1) ;;
        *) return 1 ;;
    esac

    expected="$(be10000_install_check_slot_mtd "$slot")" ||
        return 1

    [ "$target" = "$expected" ] || return 1

    be10000_install_check_physical_layout "$target" ||
        return 1

    be10000_install_check_target_unused "$target" ||
        return 1

    [ -c "/dev/$target" ] || return 1
    [ ! -L "/dev/$target" ] || return 1

    actual="$(be10000_install_devnum "/dev/$target")" ||
        return 1

    expected="$(cat "/sys/class/mtd/$target/dev")" ||
        return 1

    [ "$actual" = "$expected" ] || return 1

    printf '%s\n' "$target"
)

# Validate the size accepted by the NAND write backend.

# Universal target policy for destructive A/B operations.
# The caller must retain the shared A/B lock.
# No NAND or ENV writes are performed here.

be10000_install_check_universal_target_locked() (
    local system state current active target flags
    local actual expected pending

    [ "$#" -eq 2 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$1"
    state="$2"

    case "$system" in
        stock|openwrt) ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    [ "$(be10000_install_detect_system)" = "$system" ] ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    active="$(printf '%s\n' "$state" | awk -F= '
        $1 == "ACTIVE_SLOT" && NF == 2 {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    target="$(printf '%s\n' "$state" | awk -F= '
        $1 == "TARGET_SLOT" && NF == 2 {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    case "$active:$target" in
        0:1|1:0) ;;
        *) return 1 ;;
    esac

    flags="$(be10000_install_read_flags "$system")" ||
        return 1

    local required

    for required in \
        "SYSTEM=$system" \
        "ACTIVE_SLOT=$active" \
        "TARGET_SLOT=$target" \
        "BOOT_FLAGS=$flags" \
        PREFLIGHT=PASS
    do
        printf '%s\n' "$state" |
            grep -Fxq "$required" || return 1
    done

    pending="$(be10000_install_activation_expected \
        "$active" "$target" "$flags")" ||
        return 1

    [ "$pending" = "$active $active 1 1 0 0" ] ||
        return 1

    expected="$(be10000_install_check_slot_mtd "$target")" ||
        return 1

    actual="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    [ "$actual" = "$expected" ] || return 1

    expected="$(be10000_install_check_slot_mtd "$active")" ||
        return 1

    [ "$actual" != "$expected" ] || return 1

    be10000_install_check_inherited_lock ||
        return 1

    printf 'UNIVERSAL_SYSTEM=%s\n' "$system"
    printf 'UNIVERSAL_ACTIVE_SLOT=%s\n' "$active"
    printf 'UNIVERSAL_TARGET_SLOT=%s\n' "$target"
    printf 'UNIVERSAL_TARGET_MTD=%s\n' "$actual"

    echo "UNIVERSAL_TARGET_GUARD=PASS"
)

be10000_install_check_write_size() {
    local size

    [ "$#" -eq 1 ] || return 1

    size="$1"

    case "$size" in
        ''|0*|*[!0-9]*) return 1 ;;
    esac

    [ "${#size}" -le 8 ] || return 1
    [ "$size" -gt 0 ] || return 1
    [ "$size" -le 62914560 ] || return 1
    [ "$((size % 131072))" -eq 0 ] || return 1
}

# Construct the intended ubiformat operation.
# DESIGN ONLY: real NAND writing is deliberately disabled
# until transaction and readback integration are complete.

be10000_install_write_plan() (
    local system state size target

    [ "$#" -eq 3 ] || return 1

    system="$1"
    state="$2"
    size="$3"

    be10000_install_check_write_size "$size" ||
        return 1

    command -v ubiformat >/dev/null 2>&1 ||
        return 1

    target="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    printf 'WRITE_TARGET=%s\n' "$target"
    printf 'WRITE_DEVICE=/dev/%s\n' "$target"
    printf 'WRITE_IMAGE_SIZE=%s\n' "$size"
    printf 'WRITE_SUBPAGE_SIZE=2048\n'
    printf 'WRITE_VID_OFFSET=2048\n'
    printf 'WRITE_INPUT=stdin\n'
    printf 'WRITE_BACKEND=ubiformat\n'

    printf 'WRITE_COMMAND=ubiformat /dev/%s -s 2048 -O 2048 -f - -S %s -y\n' \
        "$target" "$size"

    echo "WRITE_PLAN=PASS"
    echo "NAND_WRITE=NOT_PERFORMED"
)


# Read and verify the complete inactive NAND partition.
# Caller must hold the shared A/B lock.
# No NAND modification, UBI attachment or ENV changes.


# Read NAND health counters from a validated rootfs MTD.
# Output: bad_blocks ecc_failures corrected_bits.

be10000_install_nand_health() (
    local target slot0 slot1 path
    local bad ecc corrected value

    [ "$#" -eq 1 ] || return 1

    target="$1"

    slot0="$(be10000_install_check_slot_mtd 0)" ||
        return 1

    slot1="$(be10000_install_check_slot_mtd 1)" ||
        return 1

    [ "$slot0" != "$slot1" ] || return 1

    case "$target" in
        "$slot0"|"$slot1") ;;
        *) return 1 ;;
    esac

    path="/sys/class/mtd/$target"

    [ -d "$path" ] || return 1

    bad="$(cat "$path/bad_blocks")" || return 1
    ecc="$(cat "$path/ecc_failures")" || return 1
    corrected="$(cat "$path/corrected_bits")" ||
        return 1

    for value in "$bad" "$ecc" "$corrected"; do
        case "$value" in
            0) ;;
            ''|0*|*[!0-9]*) return 1 ;;
        esac

        [ "${#value}" -le 10 ] || return 1
        [ "$value" -le 4294967295 ] || return 1
    done

    printf '%s %s %s\n' "$bad" "$ecc" "$corrected"
)

# Validate two NAND health snapshots.
# Corrected bitflips are diagnostic, not fatal.
# Counter decrease is rejected as an uncertain state.

be10000_install_check_nand_health() (
    local before after
    local bad_before ecc_before corrected_before
    local bad_after ecc_after corrected_after
    local value

    [ "$#" -eq 2 ] || return 1

    before="$1"
    after="$2"

    set -f

    set -- $before
    [ "$#" -eq 3 ] || return 1

    bad_before="$1"
    ecc_before="$2"
    corrected_before="$3"

    set -- $after
    [ "$#" -eq 3 ] || return 1

    bad_after="$1"
    ecc_after="$2"
    corrected_after="$3"

    for value in \
        "$bad_before" "$ecc_before" "$corrected_before" \
        "$bad_after" "$ecc_after" "$corrected_after"
    do
        case "$value" in
            0) ;;
            ''|0*|*[!0-9]*) return 1 ;;
        esac

        [ "${#value}" -le 10 ] || return 1
        [ "$value" -le 4294967295 ] || return 1
    done

    [ "$bad_before" = 0 ] || return 1
    [ "$ecc_before" = 0 ] || return 1

    [ "$bad_after" = 0 ] || {
        be10000_install_error "NAND bad blocks detected"
        return 1
    }

    [ "$ecc_after" = 0 ] || {
        be10000_install_error "NAND ECC failures detected"
        return 1
    }

    [ "$corrected_after" -ge "$corrected_before" ] || {
        be10000_install_error "NAND ECC counter decreased"
        return 1
    }

    printf 'NAND_CORRECTED_BEFORE=%s\n' "$corrected_before"
    printf 'NAND_CORRECTED_AFTER=%s\n' "$corrected_after"

    printf 'NAND_CORRECTED_DELTA=%s\n' \
        "$((corrected_after - corrected_before))"

    echo "NAND_HEALTH=PASS"
)

be10000_install_verify_readback() (
    local system state work expected verifier_sha
    local target actual readback size current
    local result bad_before ecc_before corrected_before
    local bad_after ecc_after corrected_after

    [ "$#" -eq 5 ] || return 1

    system="$1"
    state="$2"
    work="$3"
    expected="$4"
    verifier_sha="$5"

    case "$work" in
        /tmp/be10000-install.*) ;;
        *) return 1 ;;
    esac

    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] || return 1
    [ ! -L "$work" ] || return 1

    [ "$(stat -c '%u' "$work")" = 0 ] || return 1
    [ "$(stat -c '%a' "$work")" = 700 ] || return 1

    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    be10000_install_check_ram_tmp || return 1

    for actual in "$expected" "$verifier_sha"; do
        printf '%s\n' "$actual" |
            grep -qE '^[0-9a-f]{64}$' || return 1
    done

    [ -f "$work/factory.ubi" ] || return 1
    [ ! -L "$work/factory.ubi" ] || return 1

    [ -f "$work/be10000-ubi-verify" ] || return 1
    [ ! -L "$work/be10000-ubi-verify" ] || return 1

    actual="$(be10000_install_sha256 \
        "$work/factory.ubi")" || return 1

    [ "$actual" = "$expected" ] || return 1

    actual="$(be10000_install_sha256 \
        "$work/be10000-ubi-verify")" || return 1

    [ "$actual" = "$verifier_sha" ] || return 1

    command -v nanddump >/dev/null 2>&1 ||
        return 1

    target="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    printf 'READBACK_TARGET=%s\n' "$target"

    bad_before="$(cat \
        "/sys/class/mtd/$target/bad_blocks")" || return 1

    ecc_before="$(cat \
        "/sys/class/mtd/$target/ecc_failures")" || return 1

    corrected_before="$(cat \
        "/sys/class/mtd/$target/corrected_bits")" || return 1

    [ "$bad_before" = 0 ] || return 1
    [ "$ecc_before" = 0 ] || return 1

    case "$corrected_before" in
        ''|*[!0-9]*) return 1 ;;
    esac

    readback="$work/readback.bin"

    [ ! -e "$readback" ] || return 1
    [ ! -L "$readback" ] || return 1

    umask 077

    echo "READBACK_STARTED"

    if ! nanddump --omitoob --bb=padbad \
        -l 62914560 \
        -f "$readback" \
        "/dev/$target" >&2
    then
        be10000_install_error "nanddump failed"
        return 1
    fi

    [ -f "$readback" ] || return 1
    [ ! -L "$readback" ] || return 1

    size="$(stat -c '%s' "$readback")" || return 1

    [ "$size" = 62914560 ] || {
        be10000_install_error "incorrect readback size"
        return 1
    }

    chmod 400 "$readback" || return 1

    printf 'READBACK_SIZE=%s\n' "$size"

    bad_after="$(cat \
        "/sys/class/mtd/$target/bad_blocks")" || return 1

    ecc_after="$(cat \
        "/sys/class/mtd/$target/ecc_failures")" || return 1

    corrected_after="$(cat \
        "/sys/class/mtd/$target/corrected_bits")" || return 1

    [ "$bad_after" = 0 ] || return 1
    [ "$ecc_after" = 0 ] || return 1

    case "$corrected_after" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$corrected_after" -ge "$corrected_before" ] ||
        return 1

    printf 'READBACK_BAD_BLOCKS=%s\n' "$bad_after"
    printf 'READBACK_ECC_FAILURES=%s\n' "$ecc_after"
    printf 'READBACK_CORRECTED_BEFORE=%s\n' "$corrected_before"
    printf 'READBACK_CORRECTED_AFTER=%s\n' "$corrected_after"

    echo "READBACK_NAND_HEALTH=PASS"

    actual="$(be10000_install_sha256 "$readback")" ||
        return 1

    printf 'READBACK_SHA256=%s\n' "$actual"

    "$work/be10000-ubi-verify" \
        inspect-readback "$readback" || return 1

    result="$("$work/be10000-ubi-verify" compare \
        "$work/factory.ubi" "$readback")" || {
        printf '%s\n' "$result"
        be10000_install_error "logical readback mismatch"
        return 1
    }

    printf '%s\n' "$result"

    printf '%s\n' "$result" |
        grep -Fxq 'LOGICAL_READBACK=PASS' || return 1

    actual="$(be10000_install_sha256 \
        "$work/factory.ubi")" || return 1

    [ "$actual" = "$expected" ] || return 1

    actual="$(be10000_install_sha256 \
        "$work/be10000-ubi-verify")" || return 1

    [ "$actual" = "$verifier_sha" ] || return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    echo "READBACK_STATE_UNCHANGED=PASS"
    echo "READBACK_VERIFICATION=PASS"

    return 0
)


# Volatile interlock for an incomplete NAND write.
# All callers must hold the shared A/B lock.
# This marker does not survive a reboot.

be10000_install_write_marker_path() {
    printf '%s\n' /tmp/be10000-install-write-pending
}

be10000_install_check_write_marker_clear() {
    local marker

    marker="$(be10000_install_write_marker_path)" ||
        return 1

    if [ -e "$marker" ] || [ -L "$marker" ]; then
        be10000_install_error \
            "incomplete NAND write marker present: $marker"
        return 1
    fi

    return 0
}

be10000_install_write_marker_record() {
    local target expected number

    [ "$#" -eq 2 ] || return 1

    target="$1"
    expected="$2"

    case "$target" in
        mtd*) ;;
        *) return 1 ;;
    esac

    number="${target#mtd}"

    case "$number" in
        0) ;;
        ''|0*|*[!0-9]*) return 1 ;;
    esac

    [ "${#number}" -le 3 ] || return 1

    printf '%s\n' "$expected" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    printf 'FORMAT=1\n'
    printf 'TARGET_MTD=%s\n' "$target"
    printf 'IMAGE_SHA256=%s\n' "$expected"
}

be10000_install_create_write_marker() (
    local marker record actual

    [ "$#" -eq 2 ] || return 1

    record="$(be10000_install_write_marker_record "$@")" ||
        return 1

    be10000_install_check_ram_tmp || return 1

    marker="$(be10000_install_write_marker_path)" ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    umask 077

    (
        set -C
        printf '%s\n' "$record" > "$marker"
    ) || {
        be10000_install_error \
            "cannot create NAND write marker"
        return 1
    }

    [ -f "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u' "$marker")" = 0 ] || return 1
    [ "$(stat -c '%a' "$marker")" = 600 ] || return 1

    actual="$(cat "$marker")" || return 1

    [ "$actual" = "$record" ] || return 1

    echo "WRITE_MARKER_CREATED=PASS"
)

# Only clear the marker belonging to this transaction.
# Caller must first complete successful logical readback.

be10000_install_clear_write_marker() (
    local marker expected actual

    [ "$#" -eq 2 ] || return 1

    expected="$(be10000_install_write_marker_record "$@")" ||
        return 1

    marker="$(be10000_install_write_marker_path)" ||
        return 1

    [ -f "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u' "$marker")" = 0 ] || return 1
    [ "$(stat -c '%a' "$marker")" = 600 ] || return 1

    actual="$(cat "$marker")" || return 1

    [ "$actual" = "$expected" ] || {
        be10000_install_error \
            "NAND write marker identity mismatch"
        return 1
    }

    rm -f "$marker" || return 1

    be10000_install_check_write_marker_clear ||
        return 1

    echo "WRITE_MARKER_CLEARED=PASS"
)


# Internal NAND write backend.
#
# Preconditions:
# - Shared A/B lock is held.
# - Verified private workspace exists.
# - FD 8 references the verified image at offset zero.
#
# No ENV changes or reboot.
# Not connected to the public transaction entry point yet.


# Activation policy: confirmed -> pending.
# The bootloader selects the trial slot after reboot.
# No persistent storage operations in these functions.

be10000_install_activation_expected() (
    local active target flags

    [ "$#" -eq 3 ] || return 1

    active="$1"
    target="$2"
    flags="$3"

    case "$active:$target" in
        0:1|1:0) ;;
        *) return 1 ;;
    esac

    [ "$flags" = "$active $active 1 0 0 0" ] || {
        be10000_install_error \
            "activation requires clean confirmed boot flags"
        return 1
    }

    printf '%s\n' "$active $active 1 1 0 0"
)

# Generate six CAS triples for the existing OpenWrt ENV backend.
# Only flag_ota_reboot changes.

be10000_install_activation_transaction() (
    local active target flags expected

    [ "$#" -eq 3 ] || return 1

    active="$1"
    target="$2"
    flags="$3"

    expected="$(be10000_install_activation_expected \
        "$active" "$target" "$flags")" ||
        return 1

    [ "$expected" = "$active $active 1 1 0 0" ] ||
        return 1

    printf '%s %s %s\n' \
        flag_boot_rootfs "$active" "$active" \
        flag_last_success "$active" "$active" \
        flag_boot_success 1 1 \
        flag_ota_reboot 0 1 \
        flag_try_sys1_failed 0 0 \
        flag_try_sys2_failed 0 0
)

# Validate pending state without requiring confirmed preflight.

be10000_install_check_activation_pending() (
    local active target actual expected

    [ "$#" -eq 3 ] || return 1

    active="$1"
    target="$2"
    actual="$3"

    expected="$(be10000_install_activation_expected \
        "$active" "$target" \
        "$active $active 1 0 0 0")" ||
        return 1

    [ "$actual" = "$expected" ] || {
        be10000_install_error \
            "activation ENV readback mismatch"
        return 1
    }

    echo "ACTIVATION_PENDING_STATE=PASS"
)


# Independently verify the inactive slot before activation.
# Caller must retain the shared A/B lock through ENV mutation.
# No NAND writes or ENV changes are performed here.

be10000_install_activation_verify_locked() (
    local system state image expected verifier verifier_sha
    local current target active target_slot flags pending
    local health_before health_after work rc

    [ "$#" -eq 6 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$1"
    state="$2"
    image="$3"
    expected="$4"
    verifier="$5"
    verifier_sha="$6"

    case "$system" in
        stock|openwrt) ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    [ "$(be10000_install_detect_system)" = "$system" ] ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    active="$(printf '%s\n' "$state" | awk -F= '
        $1 == "ACTIVE_SLOT" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    target_slot="$(printf '%s\n' "$state" | awk -F= '
        $1 == "TARGET_SLOT" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    flags="$(printf '%s\n' "$state" | awk -F= '
        $1 == "BOOT_FLAGS" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    pending="$(be10000_install_activation_expected \
        "$active" "$target_slot" "$flags")" ||
        return 1

    target="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    health_before="$(be10000_install_nand_health \
        "$target")" || return 1

    be10000_install_check_nand_health \
        "$health_before" "$health_before" ||
        return 1

    printf 'ACTIVATION_ACTIVE_SLOT=%s\n' "$active"
    printf 'ACTIVATION_TARGET_SLOT=%s\n' "$target_slot"
    printf 'ACTIVATION_TARGET_MTD=%s\n' "$target"
    printf 'ACTIVATION_EXPECTED_FLAGS=%s\n' "$pending"

    work="$(be10000_install_prepare_workspace \
        "$image" "$expected" \
        "$verifier" "$verifier_sha")" ||
        return 1

    printf 'ACTIVATION_WORKSPACE=%s\n' "$work"

    rc=0

    be10000_install_verify_readback \
        "$system" "$state" "$work" \
        "$expected" "$verifier_sha" ||
        rc=$?

    if ! be10000_install_cleanup_workspace "$work"; then
        be10000_install_error \
            "activation verification workspace cleanup failed"
        return 1
    fi

    echo "ACTIVATION_WORKSPACE_CLEANUP=PASS"

    [ "$rc" -eq 0 ] || return 1

    health_after="$(be10000_install_nand_health \
        "$target")" || return 1

    be10000_install_check_nand_health \
        "$health_before" "$health_after" ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    current="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    [ "$current" = "$target" ] || return 1

    be10000_install_check_inherited_lock ||
        return 1

    echo "ACTIVATION_NAND_VERIFIED=PASS"
    echo "ACTIVATION_STATE_UNCHANGED=PASS"
    echo "ACTIVATION_VERIFICATION=PASS"
)


# Internal activation backend.
# Caller must independently verify the target NAND under
# the same uninterrupted A/B lock before invoking this function.
# No automatic retries or reboot.


# Read-only APPSBLENV snapshot.
# This function also works after the storage-uncertain marker
# is created, when ordinary confirmed preflight is prohibited.

be10000_install_env_snapshot_locked() (
    local system work name env output actual
    local bad ecc corrected_before corrected_after

    [ "$#" -eq 3 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$1"
    work="$2"
    name="$3"

    case "$system" in
        stock|openwrt) ;;
        *) return 1 ;;
    esac

    case "$name" in
        env-before.bin|env-after.bin) ;;
        *) return 1 ;;
    esac

    case "$work" in
        /tmp/be10000-install.*) ;;
        *) return 1 ;;
    esac

    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] || return 1
    [ ! -L "$work" ] || return 1

    [ "$(stat -c '%u' "$work")" = 0 ] || return 1
    [ "$(stat -c '%a' "$work")" = 700 ] || return 1

    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_ram_tmp ||
        return 1

    [ "$(be10000_install_detect_system)" = "$system" ] ||
        return 1

    env="$(be10000_install_check_env_mtd)" ||
        return 1

    # Validated physical ENV location for BE10000 RC01.
    [ "$env" = mtd17 ] || return 1

    [ -c "/dev/$env" ] || return 1
    [ ! -L "/dev/$env" ] || return 1

    [ "$(cat "/sys/class/mtd/$env/type")" = nand ] ||
        return 1

    [ "$(cat "/sys/class/mtd/$env/size")" = 524288 ] ||
        return 1

    [ "$(cat "/sys/class/mtd/$env/erasesize")" = 131072 ] ||
        return 1

    [ "$(cat "/sys/class/mtd/$env/writesize")" = 2048 ] ||
        return 1

    actual="$(be10000_install_devnum "/dev/$env")" ||
        return 1

    [ "$actual" = "$(cat "/sys/class/mtd/$env/dev")" ] ||
        return 1

    bad="$(cat "/sys/class/mtd/$env/bad_blocks")" ||
        return 1

    ecc="$(cat "/sys/class/mtd/$env/ecc_failures")" ||
        return 1

    [ "$bad" = 0 ] || return 1
    [ "$ecc" = 0 ] || return 1

    corrected_before="$(cat "/sys/class/mtd/$env/corrected_bits")" ||
        return 1

    case "$corrected_before" in
        ''|*[!0-9]*) return 1 ;;
    esac

    output="$work/$name"

    [ ! -e "$output" ] || return 1
    [ ! -L "$output" ] || return 1

    umask 077

    command -v nanddump >/dev/null 2>&1 ||
        return 1

    nanddump --omitoob --bb=padbad \
        -l 524288 \
        -f "$output" \
        "/dev/$env" >&2 ||
        return 1

    [ -f "$output" ] || return 1
    [ ! -L "$output" ] || return 1

    [ "$(stat -c '%s' "$output")" = 524288 ] ||
        return 1

    chmod 400 "$output" || return 1

    [ "$(cat "/sys/class/mtd/$env/bad_blocks")" = 0 ] ||
        return 1

    [ "$(cat "/sys/class/mtd/$env/ecc_failures")" = 0 ] ||
        return 1

    corrected_after="$(cat "/sys/class/mtd/$env/corrected_bits")" ||
        return 1

    case "$corrected_after" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$corrected_after" -ge "$corrected_before" ] ||
        return 1

    actual="$(be10000_install_sha256 "$output")" ||
        return 1

    printf 'ENV_SNAPSHOT_FILE=%s\n' "$name"
    printf 'ENV_SNAPSHOT_SHA256=%s\n' "$actual"
    printf 'ENV_CORRECTED_BEFORE=%s\n' "$corrected_before"
    printf 'ENV_CORRECTED_AFTER=%s\n' "$corrected_after"

    be10000_install_check_inherited_lock ||
        return 1

    echo "ENV_SNAPSHOT_NAND_HEALTH=PASS"
    echo "ENV_SNAPSHOT=PASS"
)

# Validate the private, trusted ENV verifier before execution.

be10000_install_check_env_verifier() (
    local work expected binary actual

    [ "$#" -eq 2 ] || return 1

    work="$1"
    expected="$2"

    printf '%s\n' "$expected" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    case "$work" in
        /tmp/be10000-install.*) ;;
        *) return 1 ;;
    esac

    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] || return 1
    [ ! -L "$work" ] || return 1

    [ "$(stat -c '%u' "$work")" = 0 ] || return 1
    [ "$(stat -c '%a' "$work")" = 700 ] || return 1

    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    binary="$work/be10000-env-verify"

    [ -f "$binary" ] || return 1
    [ ! -L "$binary" ] || return 1

    [ "$(stat -c '%u' "$binary")" = 0 ] || return 1
    [ "$(stat -c '%a' "$binary")" = 500 ] || return 1

    [ "$(stat -c '%d' "$binary")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    actual="$(be10000_install_sha256 "$binary")" ||
        return 1

    [ "$actual" = "$expected" ] || return 1

    echo "ENV_VERIFIER_INTEGRITY=PASS"
)

be10000_install_activation_backend_locked() (
    local system state active target flags
    local expected current actual transaction marker
    local work env_sha before_sha result

    [ "$#" -eq 7 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$1"
    state="$2"
    active="$3"
    target="$4"
    flags="$5"
    work="$6"
    env_sha="$7"

    set -f
    umask 077

    case "$system" in
        stock)
            command -v nvram >/dev/null 2>&1 ||
                return 1
            ;;

        openwrt)
            command -v fw_printenv >/dev/null 2>&1 ||
                return 1

            command -v fw_setenv >/dev/null 2>&1 ||
                return 1
            ;;

        *)
            return 1
            ;;
    esac

    expected="$(be10000_install_activation_expected \
        "$active" "$target" "$flags")" ||
        return 1

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_ram_tmp ||
        return 1

    [ "$(be10000_install_detect_system)" = "$system" ] ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    local required

    for required in \
        "SYSTEM=$system" \
        "ACTIVE_SLOT=$active" \
        "TARGET_SLOT=$target" \
        "BOOT_FLAGS=$flags" \
        PREFLIGHT=PASS
    do
        printf '%s\n' "$state" |
            grep -Fxq "$required" || return 1
    done

    be10000_install_check_write_target \
        "$system" "$state" >/dev/null ||
        return 1

    actual="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$actual" = "$flags" ] || return 1

    transaction="$(be10000_install_activation_transaction \
        "$active" "$target" "$flags")" ||
        return 1

    set -- $transaction

    [ "$#" -eq 18 ] || return 1

    marker=/tmp/be10000-ab-storage-uncertain

    [ ! -e "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1

    printf 'ACTIVATION_SYSTEM=%s\n' "$system"
    printf 'ACTIVATION_FLAGS_BEFORE=%s\n' "$flags"
    printf 'ACTIVATION_FLAGS_EXPECTED=%s\n' "$expected"

    be10000_install_check_env_verifier \
        "$work" "$env_sha" || return 1

    be10000_install_env_snapshot_locked \
        "$system" "$work" env-before.bin ||
        return 1

    result="$("$work/be10000-env-verify" check \
        "$work/env-before.bin" "$flags")" ||
        return 1

    printf '%s\n' "$result"

    printf '%s\n' "$result" |
        grep -Fxq 'ENV_CHECK=PASS' || return 1

    printf '%s\n' "$result" |
        grep -Fxq 'PERSISTENT_ENV_FLAGS=PASS' ||
        return 1

    before_sha="$(be10000_install_sha256 \
        "$work/env-before.bin")" || return 1

    echo "PERSISTENT_ENV_BEFORE=PASS"

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    echo "ACTIVATION_ENV_PREFLIGHT=PASS"

    (
        set -C
        printf '%s\n' "activation in progress" > "$marker"
    ) || return 1

    [ -f "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u' "$marker")" = 0 ] || return 1
    [ "$(stat -c '%a' "$marker")" = 600 ] || return 1

    echo "ACTIVATION_STORAGE_MARKER_CREATED=PASS"

    # No confirmed preflight after creating the marker:
    # the marker intentionally blocks ordinary transactions.

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    actual="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$actual" = "$flags" ] || return 1

    be10000_install_check_env_verifier \
        "$work" "$env_sha" || return 1

    [ "$(be10000_install_sha256 "$work/env-before.bin")" = \
        "$before_sha" ] || return 1

    echo "ACTIVATION_ENV_WRITE_STARTED"

    case "$system" in
        stock)
            # STOCK has no project CAS implementation.
            # Change only the OTA request flag.

            if ! nvram set flag_ota_reboot=1; then
                be10000_install_error \
                    "STOCK nvram set failed; retry prohibited"
                return 1
            fi

            actual="$(be10000_install_read_flags stock)" ||
                return 1

            [ "$actual" = "$expected" ] || {
                be10000_install_error \
                    "STOCK staged flags mismatch"
                return 1
            }

            echo "STOCK_STAGED_FLAGS=PASS"

            if ! nvram commit; then
                be10000_install_error \
                    "STOCK nvram commit failed; retry prohibited"
                return 1
            fi

            echo "STOCK_NVRAM_COMMIT=PASS"
            ;;

        openwrt)
            if ! fw_setenv --strict-config --cas "$@"; then
                be10000_install_error \
                    "activation CAS failed; retry prohibited"
                return 1
            fi

            echo "OPENWRT_ACTIVATION_CAS=PASS"
            ;;

        *)
            return 1
            ;;
    esac

    actual="$(be10000_install_read_flags "$system")" ||
        return 1

    printf 'ACTIVATION_FLAGS_AFTER=%s\n' "$actual"

    be10000_install_check_activation_pending \
        "$active" "$target" "$actual" ||
        return 1

    [ "$(be10000_install_detect_system)" = "$system" ] ||
        return 1

    be10000_install_check_inherited_lock ||
        return 1

    [ -f "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1

    [ "$(cat "$marker")" = "activation in progress" ] ||
        return 1

    be10000_install_env_snapshot_locked \
        "$system" "$work" env-after.bin ||
        return 1

    be10000_install_check_env_verifier \
        "$work" "$env_sha" || return 1

    [ "$(be10000_install_sha256 "$work/env-before.bin")" = \
        "$before_sha" ] || return 1

    result="$("$work/be10000-env-verify" compare-activation \
        "$work/env-before.bin" \
        "$work/env-after.bin" "$active")" ||
        return 1

    printf '%s\n' "$result"

    printf '%s\n' "$result" |
        grep -Fxq 'ENV_ACTIVATION_COMPARE=PASS' ||
        return 1

    printf '%s\n' "$result" |
        grep -Fxq 'ENV_UNRELATED_VARIABLES_UNCHANGED=PASS' ||
        return 1

    printf '%s\n' "$result" |
        grep -Fxq 'ENV_CHANGED_VARIABLES=1' ||
        return 1

    actual="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$actual" = "$expected" ] || return 1

    be10000_install_check_inherited_lock ||
        return 1

    [ -f "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1

    [ "$(cat "$marker")" = "activation in progress" ] ||
        return 1

    echo "PERSISTENT_ENV_AFTER=PASS"
    echo "PERSISTENT_ENV_COMPARE=PASS"

    rm -f "$marker" || return 1

    [ ! -e "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1

    echo "ACTIVATION_STORAGE_MARKER_CLEARED=PASS"
    echo "ACTIVATION_ENV_BACKEND=PASS"
    echo "REBOOT=NOT_PERFORMED"
)


# Unified activation transaction.
# The shared A/B lock is retained from initial preflight
# through independent NAND verification and ENV activation.
# Reboot is always a separate operation.


# Prepare an isolated RAM workspace containing a trusted
# ENV verifier. The caller retains the A/B lock.

be10000_install_prepare_env_workspace() (
    local source expected actual size work

    [ "$#" -eq 2 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    source="$1"
    expected="$2"

    be10000_install_check_inherited_lock >&2 ||
        return 1

    be10000_install_check_ram_tmp ||
        return 1

    printf '%s\n' "$expected" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    [ "${source%/*}" = /tmp ] || return 1
    [ -f "$source" ] || return 1
    [ ! -L "$source" ] || return 1

    [ "$(readlink -f "$source")" = "$source" ] ||
        return 1

    [ "$(stat -c '%d' "$source")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    size="$(stat -c '%s' "$source")" ||
        return 1

    case "$size" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$size" -gt 0 ] || return 1
    [ "$size" -le 1048576 ] || return 1

    actual="$(be10000_install_sha256 "$source")" ||
        return 1

    [ "$actual" = "$expected" ] || {
        be10000_install_error "ENV verifier source SHA256 mismatch"
        return 1
    }

    umask 077

    work="$(mktemp -d /tmp/be10000-install.XXXXXX)" ||
        return 1

    if ! (
        chmod 700 "$work" &&
        cp "$source" "$work/be10000-env-verify" &&
        chmod 500 "$work/be10000-env-verify" &&
        be10000_install_check_env_verifier \
            "$work" "$expected" >&2
    ); then
        be10000_install_cleanup_workspace "$work" ||
            be10000_install_error \
                "ENV workspace cleanup failed"

        return 1
    fi

    echo "ENV_WORKSPACE_PREPARED=PASS" >&2

    printf '%s\n' "$work"
)

# Read-only persistent ENV validation for activation dry-run.

be10000_install_activation_env_dry_run_locked() (
    local system state flags work env_sha
    local actual result current

    [ "$#" -eq 5 ] || return 1

    system="$1"
    state="$2"
    flags="$3"
    work="$4"
    env_sha="$5"

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    be10000_install_check_env_verifier \
        "$work" "$env_sha" || return 1

    be10000_install_env_snapshot_locked \
        "$system" "$work" env-before.bin ||
        return 1

    result="$("$work/be10000-env-verify" check \
        "$work/env-before.bin" "$flags")" ||
        return 1

    printf '%s\n' "$result"

    printf '%s\n' "$result" |
        grep -Fxq 'ENV_CHECK=PASS' || return 1

    printf '%s\n' "$result" |
        grep -Fxq 'PERSISTENT_ENV_FLAGS=PASS' ||
        return 1

    be10000_install_check_env_verifier \
        "$work" "$env_sha" || return 1

    actual="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$actual" = "$flags" ] || return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    be10000_install_check_inherited_lock ||
        return 1

    echo "PERSISTENT_ENV_BEFORE=PASS"
    echo "ACTIVATION_ENV_DRY_RUN=PASS"
)


# Fail closed when activation has already modified ENV
# but a subsequent transaction check cannot be completed.

be10000_install_activation_final_uncertain() (
    local marker

    marker=/tmp/be10000-ab-storage-uncertain

    umask 077

    if [ ! -e "$marker" ] && [ ! -L "$marker" ]; then
        (
            set -C
            printf '%s\n' "activation final state uncertain" \
                > "$marker"
        ) || be10000_install_error \
            "cannot create final uncertainty marker"
    fi

    be10000_install_error "$*; no retry or reboot"

    return 1
)

be10000_install_activation_transaction_locked() (
    local mode image expected verifier verifier_sha
    local system state current active target flags pending
    local env_verifier env_sha work rc

    [ "$#" -eq 7 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    mode="$1"
    image="$2"
    expected="$3"
    verifier="$4"
    verifier_sha="$5"
    env_verifier="$6"
    env_sha="$7"

    case "$mode" in
        activation-dry-run|activate) ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_ram_tmp ||
        return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    state="$(be10000_install_preflight_locked)" ||
        return 1

    printf '%s\n' "$state"

    active="$(printf '%s\n' "$state" | awk -F= '
        $1 == "ACTIVE_SLOT" && NF == 2 {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    target="$(printf '%s\n' "$state" | awk -F= '
        $1 == "TARGET_SLOT" && NF == 2 {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ')" || return 1

    flags="$(be10000_install_read_flags "$system")" ||
        return 1

    printf '%s\n' "$state" |
        grep -Fxq "BOOT_FLAGS=$flags" || return 1

    pending="$(be10000_install_activation_expected \
        "$active" "$target" "$flags")" ||
        return 1

    if [ "$mode" = activate ]; then
        be10000_install_check_universal_target_locked \
            "$system" "$state" || return 1
    fi

    echo "ACTIVATION_LOCKED_PREFLIGHT=PASS"

    be10000_install_activation_verify_locked \
        "$system" "$state" \
        "$image" "$expected" \
        "$verifier" "$verifier_sha" ||
        return 1

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    current="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$current" = "$flags" ] || return 1

    work="$(be10000_install_prepare_env_workspace \
        "$env_verifier" "$env_sha")" ||
        return 1

    printf 'ACTIVATION_ENV_WORKSPACE=%s\n' "$work"

    rc=0

    case "$mode" in
        activation-dry-run)
            be10000_install_activation_env_dry_run_locked \
                "$system" "$state" "$flags" \
                "$work" "$env_sha" ||
                rc=$?
            ;;

        activate)
            be10000_install_activation_backend_locked \
                "$system" "$state" \
                "$active" "$target" "$flags" \
                "$work" "$env_sha" ||
                rc=$?

            if [ "$rc" -ne 0 ]; then
                if [ -e /tmp/be10000-ab-storage-uncertain ] ||
                   [ -L /tmp/be10000-ab-storage-uncertain ]; then

                    printf 'ACTIVATION_RETAINED_WORKSPACE=%s\n' \
                        "$work"

                    be10000_install_error \
                        "ENV state uncertain; no retry or reboot"

                    return 1
                fi
            else
                current="$(be10000_install_read_flags \
                    "$system")" || rc=1

                if [ "$current" != "$pending" ]; then
                    rc=1
                fi

                if ! be10000_install_check_inherited_lock; then
                    rc=1
                fi

                if [ "$rc" -ne 0 ]; then
                    (
                        umask 077
                        set -C
                        printf '%s\n' \
                            "activation final state uncertain" \
                            > /tmp/be10000-ab-storage-uncertain
                    ) || be10000_install_error \
                        "cannot create final uncertainty marker"

                    printf 'ACTIVATION_RETAINED_WORKSPACE=%s\n' \
                        "$work"

                    be10000_install_error \
                        "final activation validation failed"

                    return 1
                fi
            fi
            ;;

        *)
            rc=1
            ;;
    esac

    if ! be10000_install_cleanup_workspace "$work"; then
        if [ "$mode" = activate ] && [ "$rc" -eq 0 ]; then
            be10000_install_activation_final_uncertain \
                "activation cleanup failed"
        fi

        be10000_install_error \
            "activation ENV workspace cleanup failed"

        return 1
    fi

    echo "ACTIVATION_ENV_WORKSPACE_CLEANUP=PASS"

    [ "$rc" -eq 0 ] || return 1

    if [ "$mode" = activate ]; then
        if ! (
            be10000_install_check_inherited_lock &&
            [ ! -e /tmp/be10000-ab-storage-uncertain ] &&
            [ ! -L /tmp/be10000-ab-storage-uncertain ] &&
            be10000_install_check_write_marker_clear &&
            be10000_install_check_upgrade_idle "$system" &&
            [ "$(be10000_install_detect_system)" = "$system" ] &&
            actual="$(be10000_install_read_flags "$system")" &&
            be10000_install_check_activation_pending \
                "$active" "$target" "$actual"
        ); then
            be10000_install_activation_final_uncertain \
                "post-cleanup activation validation failed"

            return 1
        fi

        printf 'ACTIVATION_FINAL_FLAGS=%s\n' "$pending"

        echo "ACTIVATION_TRANSACTION=PASS"
        echo "REBOOT=NOT_PERFORMED"

        return 0
    fi

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    current="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$current" = "$flags" ] || return 1

    echo "ACTIVATION_FINAL_CONFIRMED_STATE=PASS"

    printf 'ACTIVATION_CURRENT_FLAGS=%s\n' "$flags"
    printf 'ACTIVATION_PLANNED_FLAGS=%s\n' "$pending"

    echo "===== ACTIVATION CAS PLAN ====="

    be10000_install_activation_transaction \
        "$active" "$target" "$flags" ||
        return 1

    echo "ACTIVATION_PLAN=PASS"
    echo "ENV_WRITE=NOT_PERFORMED"
    echo "REBOOT=NOT_PERFORMED"
    echo "ACTIVATION_DRY_RUN=PASS"
)

# Public activation entry point.
# Use the same lock as installer and existing boot control.

be10000_install_activate() (
    local system lock

    [ "$#" -eq 7 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    case "$1" in
        activation-dry-run|activate) ;;
        *) return 1 ;;
    esac

    system="$(be10000_install_detect_system)" ||
        return 1

    case "$system" in
        openwrt)
            . /lib/functions/be10000-ab.sh ||
                return 1

            be10000_ab_locked \
                be10000_install_activation_transaction_locked \
                "$@"
            ;;

        stock)
            umask 077

            lock=/var/lock/be10000-ab.lock

            [ ! -L "$lock" ] || return 1

            if [ -e "$lock" ]; then
                [ -f "$lock" ] || return 1
            fi

            exec 9>>"$lock" || return 1

            flock -n -x 9 || return 1

            [ ! -e /tmp/be10000-sysupgrade-pending ] || return 1
            [ ! -L /tmp/be10000-sysupgrade-pending ] || return 1

            be10000_install_activation_transaction_locked \
                "$@"
            ;;

        *)
            return 1
            ;;
    esac
)

be10000_install_write_backend_locked() (
    local system state work expected verifier_sha
    local target size actual current
    local helper helper_sha
    local health_before health_written health_verified

    [ "$#" -eq 6 ] || return 1

    system="$1"
    state="$2"
    work="$3"
    expected="$4"
    verifier_sha="$5"
    helper_sha="$6"

    helper="$work/be10000-sealed-exec"

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_ram_tmp || return 1

    case "$work" in
        /tmp/be10000-install.*) ;;
        *) return 1 ;;
    esac

    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] || return 1
    [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u' "$work")" = 0 ] || return 1
    [ "$(stat -c '%a' "$work")" = 700 ] || return 1

    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    [ -f "$work/factory.ubi" ] || return 1
    [ ! -L "$work/factory.ubi" ] || return 1

    [ -f "$work/be10000-ubi-verify" ] || return 1
    [ ! -L "$work/be10000-ubi-verify" ] || return 1

    [ ! -e "$work/readback.bin" ] || return 1
    [ ! -L "$work/readback.bin" ] || return 1

    [ -f "$helper" ] || return 1
    [ ! -L "$helper" ] || return 1
    [ "$(stat -c '%u' "$helper")" = 0 ] || return 1
    [ "$(stat -c '%a' "$helper")" = 500 ] || return 1

    printf '%s\n' "$helper_sha" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    actual="$(be10000_install_sha256 "$helper")" ||
        return 1

    [ "$actual" = "$helper_sha" ] || {
        be10000_install_error "sealed helper SHA256 mismatch"
        return 1
    }

    "$helper" --check-fd8 || return 1

    echo "SEALED_INPUT_VALIDATION=PASS"

    size="$(stat -L -c '%s' \
        /proc/self/fd/8)" || return 1

    be10000_install_check_write_size "$size" ||
        return 1

    command -v ubiformat >/dev/null 2>&1 ||
        return 1

    command -v nanddump >/dev/null 2>&1 ||
        return 1

    actual="$(be10000_install_sha256 \
        "$work/be10000-ubi-verify")" || return 1

    [ "$actual" = "$verifier_sha" ] || return 1

    target="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    health_before="$(be10000_install_nand_health \
        "$target")" || return 1

    be10000_install_check_nand_health \
        "$health_before" "$health_before" ||
        return 1

    printf 'WRITE_TARGET=%s\n' "$target"
    printf 'WRITE_IMAGE_SIZE=%s\n' "$size"
    printf 'NAND_HEALTH_BEFORE=%s\n' "$health_before"

    actual="$(be10000_install_sha256 \
        /proc/self/fd/8)" || return 1

    [ "$actual" = "$expected" ] || return 1

    echo "PRE_WRITE_SHA256=PASS"

    actual="$(be10000_install_sha256 \
        "$work/factory.ubi")" || return 1

    [ "$actual" = "$expected" ] || return 1

    echo "READBACK_REFERENCE_SHA256=PASS"

    # Check that the input descriptor has not been consumed.

    actual="$(awk '
        $1 == "pos:" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ' /proc/self/fdinfo/8)" || return 1

    [ "$actual" = 0 ] || {
        be10000_install_error \
            "image descriptor is not at offset zero"
        return 1
    }

    echo "INPUT_DESCRIPTOR_POSITION=PASS"

    be10000_install_create_write_marker \
        "$target" "$expected" || return 1

    # Final target validation after creating the marker.

    current="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    [ "$current" = "$target" ] || return 1

    actual="$(be10000_install_sha256 "$helper")" ||
        return 1

    [ "$actual" = "$helper_sha" ] || return 1

    "$helper" --check-fd8 || return 1

    echo "FINAL_SEALED_INPUT_CHECK=PASS"

    echo "NAND_WRITE_STARTED"

    if ! ubiformat "/dev/$target" \
        -s 2048 \
        -O 2048 \
        -f - \
        -S "$size" \
        -y <&8
    then
        be10000_install_error "ubiformat failed"
        return 1
    fi

    echo "UBIFORMAT_RESULT=PASS"

    # Confirm the complete image was consumed.

    actual="$(awk '
        $1 == "pos:" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ' /proc/self/fdinfo/8)" || return 1

    [ "$actual" = "$size" ] || {
        be10000_install_error \
            "incomplete image consumption"
        return 1
    }

    echo "IMAGE_CONSUMPTION=PASS"

    exec 8<&-

    health_written="$(be10000_install_nand_health \
        "$target")" || return 1

    printf 'NAND_HEALTH_WRITTEN=%s\n' "$health_written"

    be10000_install_check_nand_health \
        "$health_before" "$health_written" ||
        return 1

    echo "POST_WRITE_NAND_HEALTH=PASS"

    be10000_install_verify_readback \
        "$system" "$state" "$work" \
        "$expected" "$verifier_sha" ||
        return 1

    health_verified="$(be10000_install_nand_health \
        "$target")" || return 1

    printf 'NAND_HEALTH_VERIFIED=%s\n' "$health_verified"

    be10000_install_check_nand_health \
        "$health_written" "$health_verified" ||
        return 1

    echo "POST_READBACK_NAND_HEALTH=PASS"

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    be10000_install_clear_write_marker \
        "$target" "$expected" || return 1

    echo "NAND_WRITE_VERIFIED=PASS"
    echo "BOOT_FLAGS_UNCHANGED=PASS"

    return 0
)


# Add a trusted sealed-exec helper to the private RAM workspace.
# Caller holds the shared A/B lock.

be10000_install_prepare_sealed_helper() (
    local work source expected actual size

    [ "$#" -eq 3 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    work="$1"
    source="$2"
    expected="$3"

    be10000_install_check_ram_tmp || return 1

    case "$work" in
        /tmp/be10000-install.*) ;;
        *) return 1 ;;
    esac

    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] || return 1
    [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u' "$work")" = 0 ] || return 1
    [ "$(stat -c '%a' "$work")" = 700 ] || return 1

    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    [ "${source%/*}" = /tmp ] || return 1
    [ -f "$source" ] || return 1
    [ ! -L "$source" ] || return 1

    [ "$(readlink -f "$source")" = "$source" ] ||
        return 1

    [ "$(stat -c '%d' "$source")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    printf '%s\n' "$expected" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    size="$(stat -c '%s' "$source")" || return 1

    case "$size" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$size" -gt 0 ] || return 1
    [ "$size" -le 1048576 ] || return 1

    [ ! -e "$work/be10000-sealed-exec" ] || return 1
    [ ! -L "$work/be10000-sealed-exec" ] || return 1

    actual="$(be10000_install_sha256 "$source")" ||
        return 1

    [ "$actual" = "$expected" ] || {
        be10000_install_error "source sealed helper SHA256 mismatch"
        return 1
    }

    umask 077

    cp "$source" "$work/be10000-sealed-exec" ||
        return 1

    chmod 500 "$work/be10000-sealed-exec" ||
        return 1

    actual="$(be10000_install_sha256 \
        "$work/be10000-sealed-exec")" ||
        return 1

    [ "$actual" = "$expected" ] || {
        be10000_install_error "workspace sealed helper SHA256 mismatch"
        return 1
    }

    echo "SEALED_HELPER_WORKSPACE=PASS"
)

# Validate inherited A/B lock descriptor.
# The shared lock must remain held during sealed execution.

be10000_install_check_inherited_lock() (
    local lock actual expected

    lock=/var/lock/be10000-ab.lock

    [ -f "$lock" ] || return 1
    [ ! -L "$lock" ] || return 1

    actual="$(stat -L -c '%d:%i' \
        /proc/self/fd/9)" || return 1

    expected="$(stat -c '%d:%i' "$lock")" ||
        return 1

    [ "$actual" = "$expected" ] || return 1

    # Acquire or retain the exclusive lock on the inherited
    # open file description. Fail if another owner holds it.

    flock -n -x 9 || return 1


    echo "INHERITED_AB_LOCK=PASS"
)

# Non-destructive sealed stream validation.
# No NAND operations are permitted in this function.

be10000_install_sealed_stream_check() (
    local work expected helper_sha helper actual size position

    [ "$#" -eq 3 ] || return 1

    work="$1"
    expected="$2"
    helper_sha="$3"

    be10000_install_check_inherited_lock ||
        return 1

    helper="$work/be10000-sealed-exec"

    [ -f "$helper" ] || return 1
    [ ! -L "$helper" ] || return 1

    actual="$(be10000_install_sha256 "$helper")" ||
        return 1

    [ "$actual" = "$helper_sha" ] || return 1

    "$helper" --check-fd8 || return 1

    size="$(stat -L -c '%s' /proc/self/fd/8)" ||
        return 1

    be10000_install_check_write_size "$size" ||
        return 1

    actual="$(be10000_install_sha256 \
        /proc/self/fd/8)" || return 1

    [ "$actual" = "$expected" ] || return 1

    echo "SEALED_IMAGE_SHA256=PASS"

    "$helper" --check-fd8 || return 1

    actual="$(be10000_install_sha256 - <&8)" ||
        return 1

    [ "$actual" = "$expected" ] || return 1

    echo "SEALED_STREAM_SHA256=PASS"

    position="$(awk '
        $1 == "pos:" {
            print $2
            n++
        }
        END {
            if (n != 1)
                exit 1
        }
    ' /proc/self/fdinfo/8)" || return 1

    [ "$position" = "$size" ] || return 1

    echo "SEALED_STREAM_CONSUMPTION=PASS"

    exec 8<&-

    echo "SEALED_STREAM_CHECK=PASS"
    echo "NAND_WRITE=NOT_PERFORMED"
)


# Integrated sealed transaction dispatcher.
# Only non-destructive execution is enabled at this stage.

be10000_install_sealed_transaction_locked() (
    local mode source source_sha image expected
    local verifier verifier_sha helper helper_sha
    local system state work actual rc

    [ "$#" -eq 9 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    mode="$1"
    source="$2"
    source_sha="$3"
    image="$4"
    expected="$5"
    verifier="$6"
    verifier_sha="$7"
    helper="$8"
    helper_sha="$9"

    case "$mode" in
        sealed-dry-run|sealed-write) ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    [ "${source%/*}" = /tmp ] || return 1
    [ -f "$source" ] || return 1
    [ ! -L "$source" ] || return 1

    [ "$(readlink -f "$source")" = "$source" ] ||
        return 1

    be10000_install_check_ram_tmp || return 1

    [ "$(stat -c '%d' "$source")" = "$(stat -c '%d' /tmp)" ] ||
        return 1

    actual="$(be10000_install_sha256 "$source")" ||
        return 1

    [ "$actual" = "$source_sha" ] || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    state="$(be10000_install_preflight_locked)" ||
        return 1

    printf '%s\n' "$state"

    echo "SEALED_LOCKED_PREFLIGHT=PASS"

    if [ "$mode" = sealed-write ]; then
        be10000_install_check_universal_target_locked \
            "$system" "$state" || return 1
    fi

    work="$(be10000_install_prepare_workspace \
        "$image" "$expected" \
        "$verifier" "$verifier_sha")" ||
        return 1

    printf 'WORKSPACE=%s\n' "$work"

    rc=0

    be10000_install_sealed_dispatch \
        "$mode" "$source" "$source_sha" \
        "$system" "$state" "$work" \
        "$expected" "$helper" "$helper_sha" \
        "$verifier_sha" || rc=$?

    if ! be10000_install_cleanup_workspace "$work"; then
        be10000_install_error \
            "sealed transaction workspace cleanup failed"
        return 1
    fi

    echo "SEALED_WORKSPACE_CLEANUP=PASS"

    [ "$rc" -eq 0 ] || return 1

    actual="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$actual" = "$state" ] || return 1

    be10000_install_check_write_marker_clear ||
        return 1

    echo "SEALED_FINAL_STATE_UNCHANGED=PASS"
    case "$mode" in
        sealed-dry-run)
            echo "SEALED_TRANSACTION_DRY_RUN=PASS"
            ;;
        sealed-write)
            echo "SEALED_TRANSACTION_WRITE=PASS"
            ;;
        *)
            return 1
            ;;
    esac
)

be10000_install_sealed_dispatch() (
    local mode source source_sha system state
    local work expected helper helper_sha actual
    local verifier_sha

    [ "$#" -eq 10 ] || return 1

    mode="$1"
    source="$2"
    source_sha="$3"
    system="$4"
    state="$5"
    work="$6"
    expected="$7"
    helper="$8"
    helper_sha="$9"
    verifier_sha="${10}"

    case "$mode" in
        sealed-dry-run|sealed-write) ;;
        *) return 1 ;;
    esac

    be10000_install_prepare_sealed_helper \
        "$work" "$helper" "$helper_sha" ||
        return 1

    cp "$source" "$work/be10000-install.sh" ||
        return 1

    chmod 400 "$work/be10000-install.sh" ||
        return 1

    actual="$(be10000_install_sha256 \
        "$work/be10000-install.sh")" ||
        return 1

    [ "$actual" = "$source_sha" ] || return 1

    echo "INSTALLER_WORKSPACE_INTEGRITY=PASS"

    case "$mode" in
        sealed-dry-run)
            "$work/be10000-sealed-exec" \
                "$work/factory.ubi" -- /bin/sh -c '
                    . "$1" || exit 1

                    be10000_install_sealed_stream_check \
                        "$2" "$3" "$4"
                ' sealed "$work/be10000-install.sh" \
                "$work" "$expected" "$helper_sha" ||
                return 1
            ;;

        sealed-write)
            be10000_install_check_universal_target_locked \
                "$system" "$state" || return 1

            "$work/be10000-sealed-exec" \
                "$work/factory.ubi" -- /bin/sh -c '
                    . "$1" || exit 1

                    be10000_install_write_backend_locked \
                        "$2" "$3" "$4" "$5" "$6" "$7"
                ' sealed "$work/be10000-install.sh" \
                "$system" "$state" "$work" "$expected" \
                "$verifier_sha" "$helper_sha" ||
                return 1
            ;;

        *)
            return 1
            ;;
    esac

    echo "SEALED_DISPATCH=PASS"
)

be10000_install_transaction_stream() (
    local mode system state work expected
    local image_id fd_id actual size current

    [ "$#" -eq 5 ] || return 1

    mode="$1"
    system="$2"
    state="$3"
    work="$4"
    expected="$5"

    [ "$mode" = dry-run ] || return 1

    image_id="$(stat -c '%d:%i:%s' \
        "$work/factory.ubi")" || return 1

    exec 8<"$work/factory.ubi" || return 1

    fd_id="$(stat -L -c '%d:%i:%s' \
        /proc/self/fd/8)" || return 1

    [ "$image_id" = "$fd_id" ] || return 1

    echo "PINNED_IMAGE_IDENTITY=PASS"

    actual="$(be10000_install_sha256 \
        /proc/self/fd/8)" || return 1

    [ "$actual" = "$expected" ] || return 1

    echo "PINNED_IMAGE_SHA256=PASS"

    size="$(stat -L -c '%s' \
        /proc/self/fd/8)" || return 1

    case "$size" in
        ''|*[!0-9]*) return 1 ;;
    esac

    [ "$size" -gt 0 ] || return 1
    [ "$size" -le 62914560 ] || return 1
    [ "$((size % 131072))" -eq 0 ] || return 1

    printf 'IMAGE_SIZE=%s\n' "$size"

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || {
        be10000_install_error \
            "transaction state changed"
        return 1
    }

    echo "TRANSACTION_STATE_UNCHANGED=PASS"

    be10000_install_write_plan "$system" "$state" "$size" ||
        return 1

    # Revalidate the exact inode immediately before consumption.

    actual="$(be10000_install_sha256 \
        /proc/self/fd/8)" || return 1

    [ "$actual" = "$expected" ] || return 1

    echo "PRE_STREAM_SHA256=PASS"

    case "$mode" in
        dry-run)
            actual="$(be10000_install_sha256 - <&8)" ||
                return 1

            [ "$actual" = "$expected" ] || return 1

            echo "WRITE_STREAM_SHA256=PASS"
            echo "NAND_WRITE=NOT_PERFORMED"
            ;;
        *)
            return 1
            ;;
    esac

    exec 8<&-

    echo "WRITE_STREAM_CLOSED=PASS"

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    current="$(be10000_install_preflight_locked)" ||
        return 1

    [ "$current" = "$state" ] || return 1

    echo "POST_TRANSACTION_STATE=PASS"

    return 0
)

# Must be called under the shared A/B lock.


# Unified sealed write, logical readback and activation.
# The shared A/B lock must be held by the caller.
#
# Arguments:
# source source_sha image image_sha verifier verifier_sha
# helper helper_sha env_verifier env_sha
#
# Reboot is never performed.

be10000_install_combined_locked() (
    local source source_sha image expected
    local verifier verifier_sha helper helper_sha
    local env_verifier env_sha
    local system state flags target_mtd
    local pre_env_work env_work work
    local actual health_before active target pending

    [ "$#" -eq 10 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    source="$1"
    source_sha="$2"
    image="$3"
    expected="$4"
    verifier="$5"
    verifier_sha="$6"
    helper="$7"
    helper_sha="$8"
    env_verifier="$9"
    env_sha="${10}"

    umask 077

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_ram_tmp || return 1

    printf '%s\n' "$source_sha" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    [ "${source%/*}" = /tmp ] || return 1
    [ -f "$source" ] || return 1
    [ ! -L "$source" ] || return 1

    [ "$(readlink -f "$source")" = "$source" ] ||
        return 1

    [ "$(stat -c '%d' "$source")" = \
      "$(stat -c '%d' /tmp)" ] || return 1

    actual="$(be10000_install_sha256 "$source")" ||
        return 1

    [ "$actual" = "$source_sha" ] || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    state="$(be10000_install_preflight_locked)" ||
        return 1

    printf '%s\n' "$state"

    be10000_install_check_universal_target_locked \
        "$system" "$state" || return 1

    target_mtd="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    flags="$(be10000_install_read_flags "$system")" ||
        return 1

    printf '%s\n' "$state" |
        grep -Fxq "BOOT_FLAGS=$flags" || return 1

    case "$system" in
        stock)
            command -v nvram >/dev/null 2>&1 ||
                return 1
            ;;

        openwrt)
            command -v fw_printenv >/dev/null 2>&1 ||
                return 1

            command -v fw_setenv >/dev/null 2>&1 ||
                return 1
            ;;

        *)
            return 1
            ;;
    esac

    command -v ubiformat >/dev/null 2>&1 ||
        return 1

    command -v nanddump >/dev/null 2>&1 ||
        return 1

    # Check persistent ENV before modifying NAND.

    pre_env_work="$(be10000_install_prepare_env_workspace \
        "$env_verifier" "$env_sha")" || return 1

    if ! be10000_install_activation_env_dry_run_locked \
        "$system" "$state" "$flags" \
        "$pre_env_work" "$env_sha"
    then
        be10000_install_cleanup_workspace \
            "$pre_env_work" || return 1

        return 1
    fi

    be10000_install_cleanup_workspace \
        "$pre_env_work" || return 1

    echo "COMBINED_PRE_WRITE_ENV=PASS"

    # Prepare the actual activation workspace before writing.

    env_work="$(be10000_install_prepare_env_workspace \
        "$env_verifier" "$env_sha")" || return 1

    if ! work="$(be10000_install_prepare_workspace \
        "$image" "$expected" \
        "$verifier" "$verifier_sha")"
    then
        be10000_install_cleanup_workspace \
            "$env_work" || return 1

        return 1
    fi

    printf 'COMBINED_IMAGE_WORKSPACE=%s\n' "$work"
    printf 'COMBINED_ENV_WORKSPACE=%s\n' "$env_work"

    if ! (
        be10000_install_check_universal_target_locked \
            "$system" "$state" &&
        [ "$(be10000_install_check_write_target \
            "$system" "$state")" = "$target_mtd" ] &&
        be10000_install_check_env_verifier \
            "$env_work" "$env_sha"
    ); then
        local cleanup_rc=0

        be10000_install_cleanup_workspace "$work" ||
            cleanup_rc=1

        be10000_install_cleanup_workspace "$env_work" ||
            cleanup_rc=1

        [ "$cleanup_rc" -eq 0 ] ||
            be10000_install_error \
                "pre-write workspace cleanup failed"

        return 1
    fi

    if ! health_before="$(be10000_install_nand_health \
        "$target_mtd")" ||
       ! be10000_install_check_nand_health \
        "$health_before" "$health_before"
    then
        local cleanup_rc=0

        be10000_install_cleanup_workspace "$work" ||
            cleanup_rc=1

        be10000_install_cleanup_workspace "$env_work" ||
            cleanup_rc=1

        [ "$cleanup_rc" -eq 0 ] ||
            be10000_install_error \
                "pre-write workspace cleanup failed"

        return 1
    fi

    # From this point, failures are handled conservatively.
    # Preserve workspaces and block retries after a failed
    # destructive dispatch or interrupted continuation.

    trap '
        be10000_install_activation_final_uncertain \
            "combined transaction interrupted" || :
        exit 1
    ' HUP INT TERM

    if ! be10000_install_sealed_dispatch \
        sealed-write "$source" "$source_sha" \
        "$system" "$state" "$work" \
        "$expected" "$helper" "$helper_sha" \
        "$verifier_sha"
    then
        be10000_install_activation_final_uncertain \
            "combined sealed write failed" || :

        printf 'COMBINED_RETAINED_WORKSPACE=%s\n' "$work"
        printf 'COMBINED_RETAINED_WORKSPACE=%s\n' "$env_work"

        return 1
    fi

    echo "COMBINED_SEALED_WRITE_VERIFIED=PASS"

    # Continue only after successful sealed write and
    # logical readback in this transaction.

    if ! (
        local current health_after

        be10000_install_check_universal_target_locked \
            "$system" "$state" || return 1

        current="$(be10000_install_check_write_target \
            "$system" "$state")" || return 1

        [ "$current" = "$target_mtd" ] || return 1

        actual="$(be10000_install_sha256 \
            "$work/factory.ubi")" || return 1

        [ "$actual" = "$expected" ] || return 1

        actual="$(be10000_install_sha256 \
            "$work/be10000-ubi-verify")" || return 1

        [ "$actual" = "$verifier_sha" ] || return 1

        health_after="$(be10000_install_nand_health \
            "$target_mtd")" || return 1

        be10000_install_check_nand_health \
            "$health_before" "$health_after" ||
            return 1

        active="$(printf '%s\n' "$state" | awk -F= '
            $1 == "ACTIVE_SLOT" && NF == 2 {
                print $2
                n++
            }
            END {
                if (n != 1)
                    exit 1
            }
        ')" || return 1

        target="$(printf '%s\n' "$state" | awk -F= '
            $1 == "TARGET_SLOT" && NF == 2 {
                print $2
                n++
            }
            END {
                if (n != 1)
                    exit 1
            }
        ')" || return 1

        flags="$(be10000_install_read_flags "$system")" ||
            return 1

        printf '%s\n' "$state" |
            grep -Fxq "BOOT_FLAGS=$flags" || return 1

        pending="$(be10000_install_activation_expected \
            "$active" "$target" "$flags")" ||
            return 1

        be10000_install_check_env_verifier \
            "$env_work" "$env_sha" || return 1

        be10000_install_check_inherited_lock ||
            return 1

        echo "COMBINED_TARGET_IDENTITY=PASS"
        echo "COMBINED_IMAGE_IDENTITY=PASS"
        echo "COMBINED_POST_WRITE_STATE=PASS"

        printf 'COMBINED_VERIFIED_TARGET=%s\n' "$target_mtd"
        printf 'COMBINED_VERIFIED_IMAGE=%s\n' "$expected"

        # The caller has completed sealed write and logical
        # readback under this same uninterrupted lock.

        echo "COMBINED_READBACK_REUSED=PASS"

        be10000_install_activation_backend_locked \
            "$system" "$state" \
            "$active" "$target" "$flags" \
            "$env_work" "$env_sha" ||
            return 1

        actual="$(be10000_install_read_flags \
            "$system")" || return 1

        [ "$actual" = "$pending" ] || return 1

        be10000_install_check_activation_pending \
            "$active" "$target" "$actual" ||
            return 1

        be10000_install_check_inherited_lock ||
            return 1

        be10000_install_check_write_marker_clear ||
            return 1

        be10000_install_check_markers || return 1

        printf 'COMBINED_ACTIVATION_FLAGS=%s\n' "$actual"

        echo "COMBINED_ACTIVATION=PASS"
    ); then
        be10000_install_activation_final_uncertain \
            "combined activation continuation failed" || :

        printf 'COMBINED_RETAINED_WORKSPACE=%s\n' "$work"
        printf 'COMBINED_RETAINED_WORKSPACE=%s\n' "$env_work"

        return 1
    fi

    local cleanup_rc=0

    be10000_install_cleanup_workspace "$work" ||
        cleanup_rc=1

    be10000_install_cleanup_workspace "$env_work" ||
        cleanup_rc=1

    if [ "$cleanup_rc" -ne 0 ]; then
        be10000_install_activation_final_uncertain \
            "combined workspace cleanup failed" || :

        return 1
    fi

    # Final validation after successful ENV commit and cleanup.
    # Preserve expected flags in the transaction shell.

    active="$(printf '%s\n' "$state" |
        awk -F= '$1 == "ACTIVE_SLOT" {print $2}')" ||
        {
            be10000_install_activation_final_uncertain \
                "cannot recover final active slot" || :
            return 1
        }

    target="$(be10000_install_other_slot "$active")" ||
        {
            be10000_install_activation_final_uncertain \
                "cannot recover final target slot" || :
            return 1
        }

    pending="$(be10000_install_activation_expected \
        "$active" "$target" "$flags")" ||
        {
            be10000_install_activation_final_uncertain \
                "cannot recover expected activation flags" || :
            return 1
        }

    if ! (
        be10000_install_check_inherited_lock &&
        be10000_install_check_write_marker_clear &&
        be10000_install_check_markers &&
        be10000_install_check_upgrade_idle "$system" &&
        [ "$(be10000_install_detect_system)" = "$system" ] &&
        actual="$(be10000_install_read_flags "$system")" &&
        [ "$actual" = "$pending" ] &&
        be10000_install_check_activation_pending \
            "$active" "$target" "$actual"
    ); then
        be10000_install_activation_final_uncertain \
            "combined final state validation failed" || :

        return 1
    fi

    trap - HUP INT TERM

    printf 'COMBINED_FINAL_FLAGS=%s\n' "$pending"

    echo "COMBINED_WORKSPACE_CLEANUP=PASS"
    echo "COMBINED_TRANSACTION=PASS"
    echo "REBOOT=NOT_PERFORMED"

    return 0
)



# Complete read-only installation readiness check.
# The shared A/B lock is retained for all checks.
# No NAND write, ENV commit or reboot.

be10000_install_check_locked() (
    local source source_sha image expected
    local verifier verifier_sha helper helper_sha
    local env_verifier env_sha
    local system state current flags
    local active target target_mtd pending health
    local env_work rc

    [ "$#" -eq 10 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    source="$1"
    source_sha="$2"
    image="$3"
    expected="$4"
    verifier="$5"
    verifier_sha="$6"
    helper="$7"
    helper_sha="$8"
    env_verifier="$9"
    env_sha="${10}"

    umask 077

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_ram_tmp || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    state="$(be10000_install_preflight_locked)" ||
        return 1

    printf '%s\n' "$state"

    be10000_install_check_universal_target_locked \
        "$system" "$state" || return 1

    target_mtd="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    flags="$(be10000_install_read_flags "$system")" ||
        return 1

    printf '%s\n' "$state" |
        grep -Fxq "BOOT_FLAGS=$flags" || return 1

    active="$(printf '%s\n' "$state" |
        awk -F= '
            $1 == "ACTIVE_SLOT" && NF == 2 {
                print $2
                n++
            }
            END {
                if (n != 1)
                    exit 1
            }
        ')" || return 1

    target="$(be10000_install_other_slot "$active")" ||
        return 1

    pending="$(be10000_install_activation_expected \
        "$active" "$target" "$flags")" ||
        return 1

    case "$system" in
        stock)
            command -v nvram >/dev/null 2>&1 ||
                return 1
            ;;

        openwrt)
            command -v fw_printenv >/dev/null 2>&1 ||
                return 1

            command -v fw_setenv >/dev/null 2>&1 ||
                return 1
            ;;

        *)
            return 1
            ;;
    esac

    command -v ubiformat >/dev/null 2>&1 ||
        return 1

    command -v nanddump >/dev/null 2>&1 ||
        return 1

    echo "CHECK_REQUIRED_TOOLS=PASS"

    health="$(be10000_install_nand_health \
        "$target_mtd")" || return 1

    be10000_install_check_nand_health \
        "$health" "$health" || return 1

    echo "CHECK_TARGET_NAND_HEALTH=PASS"

    # Validate the sealed image without writing NAND.

    be10000_install_sealed_transaction_locked \
        sealed-dry-run \
        "$source" "$source_sha" \
        "$image" "$expected" \
        "$verifier" "$verifier_sha" \
        "$helper" "$helper_sha" ||
        return 1

    echo "CHECK_SEALED_INPUT=PASS"

    # Validate persistent ENV without changing any flags.

    env_work="$(be10000_install_prepare_env_workspace \
        "$env_verifier" "$env_sha")" || return 1

    rc=0

    be10000_install_activation_env_dry_run_locked \
        "$system" "$state" "$flags" \
        "$env_work" "$env_sha" ||
        rc=$?

    if ! be10000_install_cleanup_workspace "$env_work"; then
        be10000_install_error \
            "read-only check ENV workspace cleanup failed"
        return 1
    fi

    [ "$rc" -eq 0 ] || return 1

    echo "CHECK_PERSISTENT_ENV=PASS"

    # Verify that the complete readiness check did not
    # change the system state or selected target.

    be10000_install_check_universal_target_locked \
        "$system" "$state" || return 1

    current="$(be10000_install_check_write_target \
        "$system" "$state")" || return 1

    [ "$current" = "$target_mtd" ] || return 1

    current="$(be10000_install_read_flags "$system")" ||
        return 1

    [ "$current" = "$flags" ] || return 1

    be10000_install_check_inherited_lock ||
        return 1

    be10000_install_check_write_marker_clear ||
        return 1

    be10000_install_check_markers || return 1

    printf 'CHECK_CURRENT_FLAGS=%s\n' "$flags"
    printf 'CHECK_PLANNED_FLAGS=%s\n' "$pending"
    printf 'CHECK_TARGET_MTD=%s\n' "$target_mtd"

    echo "CHECK_FINAL_STATE_UNCHANGED=PASS"
    echo "FULL_READ_ONLY_CHECK=PASS"
    echo "NAND_WRITE=NOT_PERFORMED"
    echo "ENV_WRITE=NOT_PERFORMED"
    echo "REBOOT=NOT_PERFORMED"

    return 0
)

# Public read-only check entry.
# Acquire the same lock used by installation and boot control.

be10000_install_check() (
    local system lock

    [ "$#" -eq 10 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    case "$system" in
        openwrt)
            . /lib/functions/be10000-ab.sh ||
                return 1

            be10000_ab_locked \
                be10000_install_check_locked "$@"
            ;;

        stock)
            umask 077

            lock=/var/lock/be10000-ab.lock

            [ ! -L "$lock" ] || return 1

            if [ -e "$lock" ]; then
                [ -f "$lock" ] || return 1
            fi

            exec 9>>"$lock" || return 1

            flock -n -x 9 || {
                be10000_install_error \
                    "another A/B operation is running"
                return 1
            }

            [ ! -e /tmp/be10000-sysupgrade-pending ] || return 1
            [ ! -L /tmp/be10000-sysupgrade-pending ] || return 1

            be10000_install_check_locked "$@"
            ;;

        *)
            return 1
            ;;
    esac
)

# Public library entry for unified installation.
# Acquire the common A/B lock exactly once and retain it
# until the complete installation transaction returns.
#
# No automatic reboot.

be10000_install_combined() (
    local system lock

    [ "$#" -eq 10 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    case "$system" in
        openwrt)
            . /lib/functions/be10000-ab.sh ||
                return 1

            be10000_ab_locked \
                be10000_install_combined_locked "$@"
            ;;

        stock)
            umask 077

            lock=/var/lock/be10000-ab.lock

            [ ! -L "$lock" ] || return 1

            if [ -e "$lock" ]; then
                [ -f "$lock" ] || return 1
            fi

            exec 9>>"$lock" || return 1

            flock -n -x 9 || {
                be10000_install_error \
                    "another A/B operation is running"
                return 1
            }

            [ ! -e /tmp/be10000-sysupgrade-pending ] || return 1
            [ ! -L /tmp/be10000-sysupgrade-pending ] || return 1

            be10000_install_combined_locked "$@"
            ;;

        *)
            return 1
            ;;
    esac
)

be10000_install_transaction_locked() (
    local mode image expected verifier verifier_sha
    local system state work rc

    [ "$#" -eq 5 ] || return 1

    mode="$1"
    image="$2"
    expected="$3"
    verifier="$4"
    verifier_sha="$5"

    [ "$mode" = dry-run ] || return 1

    be10000_install_check_write_marker_clear ||
        return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    be10000_install_check_upgrade_idle "$system" ||
        return 1

    state="$(be10000_install_preflight_locked)" ||
        return 1

    printf '%s\n' "$state"

    echo "LOCKED_PREFLIGHT=PASS"

    work="$(be10000_install_prepare_workspace \
        "$image" "$expected" \
        "$verifier" "$verifier_sha")" ||
        return 1

    printf 'WORKSPACE=%s\n' "$work"

    rc=0

    be10000_install_transaction_stream \
        "$mode" "$system" "$state" \
        "$work" "$expected" || rc=$?

    if ! be10000_install_cleanup_workspace "$work"; then
        be10000_install_error \
            "transaction workspace cleanup failed"
        return 1
    fi

    echo "WORKSPACE_CLEANUP=PASS"

    [ "$rc" -eq 0 ] || return 1

    echo "TRANSACTION_DRY_RUN=PASS"

    return 0
)

# Public transaction entry point.
# Reuse the same lock as installer preflight and A/B management.

be10000_install_transaction() (
    local system lock

    [ "$#" -eq 5 ] || return 1
    [ "$1" = dry-run ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    system="$(be10000_install_detect_system)" ||
        return 1

    case "$system" in
        openwrt)
            . /lib/functions/be10000-ab.sh ||
                return 1

            be10000_ab_locked \
                be10000_install_transaction_locked "$@"
            ;;
        stock)
            lock=/var/lock/be10000-ab.lock

            [ ! -L "$lock" ] || return 1

            umask 077

            exec 9>>"$lock" || return 1

            flock -n -x 9 || return 1

            [ ! -e /tmp/be10000-sysupgrade-pending ] || return 1
            [ ! -L /tmp/be10000-sysupgrade-pending ] || return 1

            be10000_install_transaction_locked "$@"
            ;;
        *)
            return 1
            ;;
    esac
)
