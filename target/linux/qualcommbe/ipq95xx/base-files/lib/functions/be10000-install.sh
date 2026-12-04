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
        "$work/be10000-ubi-verify" || return 1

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

            be10000_install_transaction_locked "$@"
            ;;
        *)
            return 1
            ;;
    esac
)
