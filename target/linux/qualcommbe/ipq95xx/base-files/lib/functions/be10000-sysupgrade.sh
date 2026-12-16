#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only

be10000_sysupgrade_check_capacity() (
    local available kernel root overlay value

    [ "$#" -eq 4 ] || return 1
    available="$1"
    kernel="$2"
    root="$3"
    overlay="$4"

    for value in "$available" "$kernel" "$root" "$overlay"; do
        case "$value" in
            ''|0*|*[!0-9]*) return 1 ;;
        esac
        [ "${#value}" -le 3 ] || return 1
        [ "$value" -le 480 ] || return 1
    done

    [ "$overlay" -ge 9 ] || return 1

    required=$((kernel + root + overlay))
    [ "$required" -le "$available" ] || {
        echo "BE10000: insufficient UBI capacity" >&2
        return 1
    }

    printf 'UBI_AVAILABLE_LEBS=%s\n' "$available"
    printf 'UBI_REQUIRED_LEBS=%s\n' "$required"
    printf 'UBI_REMAINING_LEBS=%s\n' "$((available - required))"
    echo "UBI_CAPACITY=PASS"
)

# Check the standard OpenWrt configuration archive.
# Read-only; archive is never extracted here.
be10000_sysupgrade_check_backup() (
    local archive size digest tar_size

    [ "$#" -eq 1 ] || return 1
    archive="$1"

    [ -f "$archive" ] || return 1
    [ ! -L "$archive" ] || return 1
    [ -s "$archive" ] || return 1

    set -o pipefail
    tar_size="$(gzip -dc "$archive" | wc -c)" || return 1
    [ "$tar_size" -ge 1024 ] || return 1
    [ "$((tar_size % 512))" -eq 0 ] || return 1
    tar -tzf "$archive" >/dev/null || return 1

    size="$(stat -c '%s' "$archive")" || return 1
    digest="$(sha256sum "$archive")" || return 1

    printf 'BACKUP_BYTES=%s\n' "$size"
    printf 'BACKUP_SHA256=%s\n' "${digest%% *}"
    echo "BACKUP_STRUCTURE=PASS"
)

# Caller must verify target UBIFS mount and hold the A/B lock.
be10000_sysupgrade_store_backup() (
    local archive dest expected actual tmp final

    [ "$#" -eq 3 ] || return 1
    archive="$1"
    dest="$2"
    expected="$3"

    [ -d "$dest" ] && [ ! -L "$dest" ] || return 1
    [ -f "$archive" ] && [ ! -L "$archive" ] || return 1
    printf '%s\n' "$expected" | grep -qE '^[0-9a-f]{64}$' || return 1
    actual="$(sha256sum "$archive")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1

    final="$dest/sysupgrade.tgz"
    [ ! -e "$final" ] && [ ! -L "$final" ] || return 1
    umask 077
    tmp="$(mktemp "$dest/.sysupgrade.XXXXXX")" || return 1
    trap 'rm -f "$tmp"' EXIT

    cp "$archive" "$tmp" || return 1
    actual="$(sha256sum "$tmp")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1
    mv "$tmp" "$final" || return 1
    sync || return 1
    actual="$(sha256sum "$final")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1

    echo "BACKUP_COPY=PASS"
    echo "BACKUP_SHA256=PASS"
)

# Caller provides a validated image and private RAM workspace.
be10000_sysupgrade_prepare_payloads() (
    local image work expected actual part size digest

    [ "$#" -eq 3 ] || return 1
    image="$1"
    work="$2"
    expected="$3"

    [ -f "$image" ] && [ ! -L "$image" ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    printf '%s\n' "$expected" | grep -qE '^[0-9a-f]{64}$' || return 1

    actual="$(sha256sum "$image")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1

    umask 077
    mkdir "$work/payloads" || return 1

    for part in kernel root; do
        tar -xOf "$image" "sysupgrade-xiaomi_be10000/$part" \
            > "$work/payloads/$part" || return 1
        [ -s "$work/payloads/$part" ] || return 1
        size="$(stat -c '%s' "$work/payloads/$part")" || return 1
        digest="$(sha256sum "$work/payloads/$part")" || return 1
        printf '%s_BYTES=%s\n' "$part" "$size"
        printf '%s_LEBS=%s\n' "$part" "$(((size + 126975) / 126976))"
        printf '%s_SHA256=%s\n' "$part" "${digest%% *}"
    done

    actual="$(sha256sum "$image")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1
    echo "SYSUPGRADE_PAYLOADS=PASS"
)

# Select requested slot; does not authorize NAND writes.
be10000_sysupgrade_select_slot() (
    local active current

    [ "$#" -eq 2 ] || return 1
    active="$1"
    current="$2"

    case "$active:$current" in
        0:0) echo 1 ;;
        1:0) echo 0 ;;
        0:1) echo 0 ;;
        1:1) echo 1 ;;
        *) return 1 ;;
    esac
)

# Resolve requested slot to validated physical MTD.
# Planning only: does not authorize NAND modification.
be10000_sysupgrade_resolve_target() (
    local active current target slot0 slot1 active_mtd target_mtd

    [ "$#" -eq 2 ] || return 1
    active="$1"
    current="$2"

    target="$(be10000_sysupgrade_select_slot "$active" "$current")" ||
        return 1

    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1
    [ "$slot0" != "$slot1" ] || return 1

    case "$active" in
        0) active_mtd="$slot0" ;;
        1) active_mtd="$slot1" ;;
        *) return 1 ;;
    esac
    case "$target" in
        0) target_mtd="$slot0" ;;
        1) target_mtd="$slot1" ;;
        *) return 1 ;;
    esac

    printf 'ACTIVE_SLOT=%s\nTARGET_SLOT=%s\n' "$active" "$target"
    printf 'ACTIVE_MTD=%s\nTARGET_MTD=%s\n' "$active_mtd" "$target_mtd"
    printf 'USE_CURRENT_SLOT=%s\n' "$current"
    echo "TARGET_RESOLUTION=PASS"
)

# Read actual capacity of an already prepared target UBI.
be10000_sysupgrade_ubi_capacity() (
    local target ubi path available total bad reserved

    [ "$#" -eq 4 ] || return 1
    target="$1"
    shift

    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1
    path="/sys/class/ubi/$ubi"

    [ "$(cat "$path/mtd_num")" = "${target#mtd}" ] || return 1
    [ "$(cat "$path/eraseblock_size")" = 126976 ] || return 1

    available="$(cat "$path/avail_eraseblocks")" || return 1
    total="$(cat "$path/total_eraseblocks")" || return 1
    bad="$(cat "$path/bad_peb_count")" || return 1
    reserved="$(cat "$path/reserved_for_bad")" || return 1

    [ "$total" = 480 ] || return 1
    [ "$bad" = 0 ] || return 1

    printf 'TARGET_UBI=%s\n' "$ubi"
    printf 'UBI_TOTAL_PEBS=%s\n' "$total"
    printf 'UBI_BAD_PEBS=%s\n' "$bad"
    printf 'UBI_BAD_BLOCK_RESERVE=%s\n' "$reserved"

    be10000_sysupgrade_check_capacity "$available" "$@"
)

# Internal destructive backend; caller must authorize target
# and establish transaction marker before invoking.
be10000_sysupgrade_prepare_ubi_locked() (
    local target active slot0 slot1 ubi rc path mode

    [ "$#" -eq 2 ] || [ "$#" -eq 3 ] || return 1
    active="$1"
    target="$2"
    mode="${3-alternate}"

    be10000_install_check_inherited_lock || return 1
    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1
    [ "$slot0" != "$slot1" ] || return 1

    case "$active:$target" in
        "$slot0:$slot1"|"$slot1:$slot0") ;;
        *) return 1 ;;
    esac

    case "$mode" in
        alternate)
            be10000_install_check_ubi "$active" "$target" || return 1
            ;;
        current)
            be10000_sysupgrade_current_nand_gate_locked \
                "$active" "$target" || return 1
            ;;
        *) return 1 ;;
    esac
    be10000_install_check_inherited_lock || return 1

    ubiformat "/dev/$target" -s 2048 -O 2048 -y || return 1
    ubiattach -m "${target#mtd}" -O 2048 || return 1

    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1
    path="/sys/class/ubi/$ubi"
    [ "$(cat "$path/mtd_num")" = "${target#mtd}" ] || return 1
    [ "$(cat "$path/volumes_count")" = 0 ] || return 1

    printf 'TARGET_UBI=%s\n' "$ubi"
    echo "TARGET_UBI_PREPARED=PASS"
)

# Internal backend: caller must authorize the prepared target.
be10000_sysupgrade_create_volumes_locked() (
    local target ubi path kernel root overlay id

    [ "$#" -eq 4 ] || return 1
    target="$1"
    kernel="$2"
    root="$3"
    overlay="$4"

    be10000_install_check_inherited_lock || return 1
    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1
    path="/sys/class/ubi/$ubi"
    [ "$(cat "$path/volumes_count")" = 0 ] || return 1
    [ -c "/dev/$ubi" ] && [ ! -L "/dev/$ubi" ] || return 1

    be10000_sysupgrade_ubi_capacity \
        "$target" "$kernel" "$root" "$overlay" || return 1

    ubimkvol "/dev/$ubi" -n 0 -N kernel \
        -s "$((kernel * 126976))" || return 1
    ubimkvol "/dev/$ubi" -n 1 -N rootfs \
        -s "$((root * 126976))" || return 1
    ubimkvol "/dev/$ubi" -n 2 -N rootfs_data -m || return 1

    [ "$(cat "$path/volumes_count")" = 3 ] || return 1
    [ "$(cat "${path}_0/name")" = kernel ] || return 1
    [ "$(cat "${path}_1/name")" = rootfs ] || return 1
    [ "$(cat "${path}_2/name")" = rootfs_data ] || return 1
    [ "$(cat "${path}_0/reserved_ebs")" = "$kernel" ] || return 1
    [ "$(cat "${path}_1/reserved_ebs")" = "$root" ] || return 1
    [ "$(cat "${path}_2/reserved_ebs")" -ge "$overlay" ] || return 1

    echo "TARGET_UBI_VOLUMES=PASS"
)

# Internal backend; requires authorized target and A/B lock.
be10000_sysupgrade_write_volume_locked() (
    local target id name payload expected ubi path dev size actual

    [ "$#" -eq 4 ] || return 1
    target="$1"
    id="$2"
    payload="$3"
    expected="$4"

    case "$id" in
        0) name=kernel ;;
        1) name=rootfs ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock || return 1
    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1
    path="/sys/class/ubi/${ubi}_$id"
    dev="/dev/${ubi}_$id"

    [ "$(cat "$path/name")" = "$name" ] || return 1
    [ -c "$dev" ] && [ ! -L "$dev" ] || return 1
    [ -f "$payload" ] && [ ! -L "$payload" ] || return 1
    [ -s "$payload" ] || return 1

    printf '%s\n' "$expected" | grep -qE '^[0-9a-f]{64}$' || return 1
    size="$(stat -c '%s' "$payload")" || return 1
    actual="$(sha256sum "$payload")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1

    ubiupdatevol "$dev" -s "$size" "$payload" || return 1
    sync || return 1

    set -o pipefail || return 1
    actual="$(head -c "$size" "$dev" | sha256sum)" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1
    [ "$(cat "$path/upd_marker")" = 0 ] || return 1
    [ "$(cat "$path/corrupted")" = 0 ] || return 1

    printf 'VOLUME_%s_WRITE=PASS\n' "$name"
    printf 'VOLUME_%s_READBACK=PASS\n' "$name"
)

# Internal backend; requires authorized target and A/B lock.
be10000_sysupgrade_restore_config_locked() (
    local target archive expected ubi path dev dest rc

    [ "$#" -eq 3 ] || return 1
    target="$1"
    archive="$2"
    expected="$3"

    be10000_install_check_inherited_lock || return 1
    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1
    path="/sys/class/ubi/${ubi}_2"
    dev="/dev/${ubi}_2"

    [ "$(cat "$path/name")" = rootfs_data ] || return 1
    [ "$(cat "$path/upd_marker")" = 0 ] || return 1
    [ "$(cat "$path/corrupted")" = 0 ] || return 1
    [ -c "$dev" ] && [ ! -L "$dev" ] || return 1

    be10000_install_check_ram_tmp || return 1
    dest="$(mktemp -d /tmp/be10000-config.XXXXXX)" || return 1

    mount -t ubifs "$dev" "$dest" || {
        rmdir "$dest"
        return 1
    }

    rc=0
    be10000_sysupgrade_store_backup \
        "$archive" "$dest" "$expected" || rc=1

    sync || rc=1
    umount "$dest" || return 1
    rmdir "$dest" || return 1
    [ "$rc" -eq 0 ] || return 1

    echo "TARGET_CONFIG_RESTORE=PASS"
)

# Identity guard only; does not authorize NAND or ENV writes.
be10000_sysupgrade_check_identity_locked() (
    local active slot0 slot1 flags actual env

    [ "$#" -eq 4 ] || return 1
    active="$1"
    flags="$4"

    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock || return 1
    [ "$(be10000_install_detect_system)" = openwrt ] || return 1

    actual="$(be10000_install_slot_from_cmdline "$(cat /proc/cmdline)")" || return 1
    [ "$actual" = "$active" ] || return 1

    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1
    env="$(be10000_install_check_env_mtd)" || return 1

    [ "$slot0" = "$2" ] && [ "$slot1" = "$3" ] || return 1
    [ "$slot0" != "$slot1" ] || return 1
    [ "$env" != "$slot0" ] && [ "$env" != "$slot1" ] || return 1

    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$flags" ] || return 1
    be10000_install_check_confirmed "$active" "$actual" || return 1

    echo "SYSUPGRADE_IDENTITY=PASS"
)

# Capture persistent ENV before destructive NAND operations.
be10000_sysupgrade_capture_env_locked() (
    local active slot0 slot1 flags work env_sha result digest

    [ "$#" -eq 6 ] || return 1
    active="$1"
    slot0="$2"
    slot1="$3"
    flags="$4"
    work="$5"
    env_sha="$6"

    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    be10000_install_check_env_verifier "$work" "$env_sha" >&2 || return 1
    be10000_install_env_snapshot_locked \
        openwrt "$work" env-before.bin >&2 || return 1

    result="$("$work/be10000-env-verify" check \
        "$work/env-before.bin" "$flags")" || return 1
    printf '%s\n' "$result" >&2
    printf '%s\n' "$result" | grep -Fxq 'ENV_CHECK=PASS' || return 1
    printf '%s\n' "$result" | grep -Fxq 'PERSISTENT_ENV_FLAGS=PASS' || return 1

    digest="$(be10000_install_sha256 "$work/env-before.bin")" || return 1
    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" >&2 || return 1

    echo "SYSUPGRADE_ENV_CAPTURE=PASS" >&2
    printf '%s\n' "$digest"
)

# Verify persistent ENV immediately before activation.
be10000_sysupgrade_recheck_env_locked() (
    local active slot0 slot1 flags work env_sha before_sha fresh

    [ "$#" -eq 7 ] || return 1
    active="$1"
    slot0="$2"
    slot1="$3"
    flags="$4"
    work="$5"
    env_sha="$6"
    before_sha="$7"

    be10000_install_check_env_verifier "$work" "$env_sha" || return 1
    [ "$(be10000_install_sha256 "$work/env-before.bin")" = "$before_sha" ] || return 1

    fresh="$(be10000_install_prepare_env_workspace \
        /tmp/be10000-env-verify "$env_sha")" || return 1
    trap 'be10000_install_cleanup_workspace "$fresh" >&2' EXIT

    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" || return 1
    be10000_install_env_snapshot_locked \
        openwrt "$fresh" env-before.bin || return 1

    [ "$(be10000_install_sha256 "$fresh/env-before.bin")" = "$before_sha" ] || return 1
    cmp -s "$work/env-before.bin" "$fresh/env-before.bin" || return 1

    echo "SYSUPGRADE_PERSISTENT_ENV_UNCHANGED=PASS"
)

# Internal ENV CAS backend for alternate-slot upgrade.
# Caller must complete NAND verification and ENV recheck.
be10000_sysupgrade_env_cas_locked() (
    local active target flags transaction actual marker

    [ "$#" -eq 3 ] || return 1
    active="$1"
    target="$2"
    flags="$3"
    marker=/tmp/be10000-ab-storage-uncertain

    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock || return 1
    transaction="$(be10000_install_activation_transaction \
        "$active" "$target" "$flags")" || return 1
    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$flags" ] || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1

    set -f
    set -- $transaction
    [ "$#" -eq 18 ] || return 1
    umask 077
    (set -C; echo "activation in progress" > "$marker") || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1

    be10000_install_check_inherited_lock || return 1
    fw_setenv --strict-config --cas "$@" || return 1
    actual="$(be10000_install_read_flags openwrt)" || return 1
    be10000_install_check_activation_pending \
        "$active" "$target" "$actual" || return 1
    echo "SYSUPGRADE_ENV_CAS=PASS"
)

# Verify persistent ENV after alternate-slot activation.
be10000_sysupgrade_verify_activation_locked() (
    local active target work env_sha before_sha marker actual result
    [ "$#" -eq 5 ] || return 1
    active="$1"; target="$2"; work="$3"
    env_sha="$4"; before_sha="$5"
    marker=/tmp/be10000-ab-storage-uncertain

    be10000_install_check_inherited_lock || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "activation in progress" ] || return 1
    be10000_install_check_env_verifier "$work" "$env_sha" || return 1
    [ "$(be10000_install_sha256 "$work/env-before.bin")" = "$before_sha" ] || return 1
    be10000_install_env_snapshot_locked openwrt "$work" env-after.bin || return 1

    result="$("$work/be10000-env-verify" compare-activation \
        "$work/env-before.bin" "$work/env-after.bin" "$active")" || return 1
    printf '%s\n' "$result"
    for actual in ENV_ACTIVATION_COMPARE=PASS \
        ENV_UNRELATED_VARIABLES_UNCHANGED=PASS ENV_CHANGED_VARIABLES=1
    do
        printf '%s\n' "$result" | grep -Fxq "$actual" || return 1
    done
    actual="$(be10000_install_read_flags openwrt)" || return 1
    be10000_install_check_activation_pending "$active" "$target" "$actual" || return 1
    be10000_install_check_inherited_lock || return 1
    echo "SYSUPGRADE_PERSISTENT_ACTIVATION=PASS"
)

# Finalize verified target NAND without clearing transaction marker.
be10000_sysupgrade_finish_nand_locked() (
    local target image_sha before after marker record ubi rc
    [ "$#" -eq 3 ] || return 1
    target="$1"; image_sha="$2"; before="$3"

    be10000_install_check_inherited_lock || return 1
    marker="$(be10000_install_write_marker_path)" || return 1
    record="$(be10000_install_write_marker_record "$target" "$image_sha")" || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "$record" ] || return 1

    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1
    [ "$(cat "/sys/class/ubi/$ubi/mtd_num")" = "${target#mtd}" ] || return 1
    sync || return 1
    ubidetach -m "${target#mtd}" || return 1

    rc=0
    be10000_install_ubi_for_mtd "$target" >/dev/null || rc=$?
    [ "$rc" -eq 1 ] || return 1

    after="$(be10000_install_nand_health "$target")" || return 1
    be10000_install_check_nand_health "$before" "$after" || return 1
    be10000_install_check_inherited_lock || return 1
    [ "$(cat "$marker")" = "$record" ] || return 1

    echo "TARGET_UBI_DETACHED=PASS"
    echo "SYSUPGRADE_NAND_FINAL=PASS"
)

# Internal NAND transaction for an authorized alternate slot.
be10000_sysupgrade_nand_locked() (
    local active target work image_sha kl rl kh rh archive ah before mode
    [ "$#" -eq 10 ] || [ "$#" -eq 11 ] || return 1
    active="$1"; target="$2"; work="$3"; image_sha="$4"
    kl="$5"; rl="$6"; kh="$7"; rh="$8"; archive="$9"; ah="${10}"

    mode="${11-alternate}"
    case "$mode" in
        alternate) ;;
        current)
            be10000_sysupgrade_current_nand_gate_locked \
                "$active" "$target" || return 1
            ;;
        *) return 1 ;;
    esac

    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock || return 1
    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1
    before="$(be10000_install_nand_health "$target")" || return 1
    be10000_install_check_nand_health "$before" "$before" || return 1

    be10000_install_create_write_marker "$target" "$image_sha" || return 1
    be10000_sysupgrade_prepare_ubi_locked "$active" "$target" "$mode" || return 1
    be10000_sysupgrade_create_volumes_locked "$target" "$kl" "$rl" 9 || return 1
    be10000_sysupgrade_write_volume_locked "$target" 0 "$work/payloads/kernel" "$kh" || return 1
    be10000_sysupgrade_write_volume_locked "$target" 1 "$work/payloads/root" "$rh" || return 1

    if [ -n "$archive" ]; then
        be10000_sysupgrade_restore_config_locked "$target" "$archive" "$ah" || return 1
    else
        [ -z "$ah" ] || return 1
    fi

    be10000_sysupgrade_finish_nand_locked "$target" "$image_sha" "$before" || return 1
    echo "SYSUPGRADE_NAND_TRANSACTION=PASS"
)

# Validate all prepared inputs before any destructive operation.
be10000_sysupgrade_check_inputs() (
    local work kl rl kh rh archive ah part file size hash lebs actual
    [ "$#" -eq 7 ] || return 1
    work="$1"; kl="$2"; rl="$3"; kh="$4"; rh="$5"
    archive="$6"; ah="$7"

    [ -d "$work/payloads" ] && [ ! -L "$work/payloads" ] || return 1
    be10000_sysupgrade_check_capacity 436 "$kl" "$rl" 9 || return 1

    for part in kernel root; do
        case "$part" in
            kernel) hash="$kh"; lebs="$kl" ;;
            root) hash="$rh"; lebs="$rl" ;;
        esac
        file="$work/payloads/$part"
        [ -f "$file" ] && [ ! -L "$file" ] && [ -s "$file" ] || return 1
        size="$(stat -c '%s' "$file")" || return 1
        [ "$size" -le 62914560 ] || return 1
        [ "$(((size + 126975) / 126976))" = "$lebs" ] || return 1
        actual="$(sha256sum "$file")" || return 1
        [ "${actual%% *}" = "$hash" ] || return 1
    done

    if [ -n "$archive" ]; then
        be10000_sysupgrade_check_backup "$archive" || return 1
        actual="$(sha256sum "$archive")" || return 1
        [ "${actual%% *}" = "$ah" ] || return 1
    else
        [ -z "$ah" ] || return 1
    fi
    echo "SYSUPGRADE_INPUTS=PASS"
)

# Internal transaction; requires authorized RAMFS context.
be10000_sysupgrade_transaction_locked() (
    local active slot0 slot1 flags work image_sha kl rl kh rh
    local archive ah env_sha target active_mtd target_mtd before marker
    [ "$#" -eq 13 ] || return 1
    active="$1"; slot0="$2"; slot1="$3"; flags="$4"
    work="$5"; image_sha="$6"; kl="$7"; rl="$8"
    kh="$9"; rh="${10}"; archive="${11}"; ah="${12}"; env_sha="${13}"

    case "$active" in
        0) target=1; active_mtd="$slot0"; target_mtd="$slot1" ;;
        1) target=0; active_mtd="$slot1"; target_mtd="$slot0" ;;
        *) return 1 ;;
    esac

    be10000_sysupgrade_check_identity_locked "$active" "$slot0" "$slot1" "$flags" || return 1
    be10000_sysupgrade_check_inputs "$work" "$kl" "$rl" "$kh" "$rh" "$archive" "$ah" || return 1
    before="$(be10000_sysupgrade_capture_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$env_sha")" || return 1

    be10000_sysupgrade_nand_locked "$active_mtd" "$target_mtd" "$work" "$image_sha" "$kl" "$rl" "$kh" "$rh" "$archive" "$ah" || return 1
    be10000_sysupgrade_recheck_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$env_sha" "$before" || return 1
    be10000_sysupgrade_env_cas_locked "$active" "$target" "$flags" || return 1
    be10000_sysupgrade_verify_activation_locked "$active" "$target" "$work" "$env_sha" "$before" || return 1

    be10000_install_check_inherited_lock || return 1
    marker=/tmp/be10000-ab-storage-uncertain
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "activation in progress" ] || return 1
    be10000_install_clear_write_marker "$target_mtd" "$image_sha" || return 1
    rm -f "$marker" || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1

    echo "SYSUPGRADE_TRANSACTION=PASS"
    echo "REBOOT=NOT_PERFORMED"
)

# Plan fallback selection; no physical ENV modification.
be10000_sysupgrade_fallback_expected() (
    local active fallback flags
    [ "$#" -eq 3 ] || return 1
    active="$1"; fallback="$2"; flags="$3"

    case "$active:$fallback" in
        0:1|1:0) ;;
        *) return 1 ;;
    esac
    [ "$flags" = "$active $active 1 0 0 0" ] || return 1

    printf '%s\n' "$fallback $fallback 1 0 0 0"
)

be10000_sysupgrade_fallback_transaction() (
    local active fallback expected
    [ "$#" -eq 3 ] || return 1
    active="$1"; fallback="$2"
    expected="$(be10000_sysupgrade_fallback_expected "$@")" || return 1
    [ "$expected" = "$fallback $fallback 1 0 0 0" ] || return 1

    printf '%s %s %s\n' \
        flag_boot_rootfs "$active" "$fallback" \
        flag_last_success "$active" "$fallback" \
        flag_boot_success 1 1 \
        flag_ota_reboot 0 0 \
        flag_try_sys1_failed 0 0 \
        flag_try_sys2_failed 0 0
)

# Internal backend: requires verified bootable fallback slot,
# RAMFS isolation and persistent ENV recheck before invocation.
be10000_sysupgrade_fallback_cas_locked() (
    local active fallback flags expected plan actual marker
    [ "$#" -eq 3 ] || return 1
    active="$1"; fallback="$2"; flags="$3"
    marker=/tmp/be10000-ab-storage-uncertain

    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock || return 1
    be10000_install_check_ram_tmp || return 1
    expected="$(be10000_sysupgrade_fallback_expected "$@")" || return 1
    plan="$(be10000_sysupgrade_fallback_transaction "$@")" || return 1
    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$flags" ] || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1

    set -f
    set -- $plan
    [ "$#" -eq 18 ] || return 1
    umask 077
    (set -C; echo "fallback selection in progress" > "$marker") || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1

    be10000_install_check_inherited_lock || return 1
    fw_setenv --strict-config --cas "$@" || return 1
    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$expected" ] || return 1

    echo "SYSUPGRADE_FALLBACK_CAS=PASS"
)

# Verify persistent fallback selection after CAS.
be10000_sysupgrade_verify_fallback_locked() (
    local active fallback work env_sha before_sha marker result actual
    [ "$#" -eq 5 ] || return 1
    active="$1"; fallback="$2"; work="$3"
    env_sha="$4"; before_sha="$5"
    marker=/tmp/be10000-ab-storage-uncertain

    case "$active:$fallback" in
        0:1|1:0) ;;
        *) return 1 ;;
    esac
    be10000_install_check_inherited_lock || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "fallback selection in progress" ] || return 1
    be10000_install_check_env_verifier "$work" "$env_sha" || return 1
    [ "$(be10000_install_sha256 "$work/env-before.bin")" = "$before_sha" ] || return 1
    be10000_install_env_snapshot_locked openwrt "$work" env-after.bin || return 1

    result="$("$work/be10000-env-verify" compare-fallback \
        "$work/env-before.bin" "$work/env-after.bin" "$active")" || return 1
    printf '%s\n' "$result"
    for actual in ENV_FALLBACK_COMPARE=PASS \
        ENV_UNRELATED_VARIABLES_UNCHANGED=PASS ENV_CHANGED_VARIABLES=2
    do
        printf '%s\n' "$result" | grep -Fxq "$actual" || return 1
    done
    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$fallback $fallback 1 0 0 0" ] || return 1
    be10000_install_check_inherited_lock || return 1
    echo "SYSUPGRADE_PERSISTENT_FALLBACK=PASS"
)

# Internal fallback transaction.
# Caller must establish verified fallback and RAMFS isolation.
be10000_sysupgrade_select_fallback_locked() (
    local active fallback slot0 slot1 flags work env_sha before marker
    [ "$#" -eq 7 ] || return 1
    active="$1"; fallback="$2"; slot0="$3"; slot1="$4"
    flags="$5"; work="$6"; env_sha="$7"
    marker=/tmp/be10000-ab-storage-uncertain

    be10000_sysupgrade_fallback_expected "$active" "$fallback" "$flags" >/dev/null || return 1
    be10000_install_check_inherited_lock || return 1
    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1

    before="$(be10000_sysupgrade_capture_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$env_sha")" || return 1
    be10000_sysupgrade_recheck_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$env_sha" "$before" || return 1
    be10000_sysupgrade_fallback_cas_locked "$active" "$fallback" "$flags" || return 1
    be10000_sysupgrade_verify_fallback_locked "$active" "$fallback" "$work" "$env_sha" "$before" || return 1

    be10000_install_check_inherited_lock || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "fallback selection in progress" ] || return 1
    rm -f "$marker" || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1

    echo "SYSUPGRADE_FALLBACK_TRANSACTION=PASS"
    echo "REBOOT=NOT_PERFORMED"
)

# Runtime slot differs deliberately from persistent boot selection.
be10000_sysupgrade_check_fallback_identity_locked() (
    local running fallback slot0 slot1 actual env
    [ "$#" -eq 4 ] || return 1
    running="$1"; fallback="$2"

    case "$running:$fallback" in
        0:1|1:0) ;;
        *) return 1 ;;
    esac
    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock || return 1
    [ "$(be10000_install_detect_system)" = openwrt ] || return 1

    actual="$(be10000_install_slot_from_cmdline "$(cat /proc/cmdline)")" || return 1
    [ "$actual" = "$running" ] || return 1

    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1
    env="$(be10000_install_check_env_mtd)" || return 1
    [ "$slot0" = "$3" ] && [ "$slot1" = "$4" ] || return 1
    [ "$slot0" != "$slot1" ] || return 1
    [ "$env" != "$slot0" ] && [ "$env" != "$slot1" ] || return 1

    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$fallback $fallback 1 0 0 0" ] || return 1
    be10000_install_check_inherited_lock || return 1

    echo "SYSUPGRADE_FALLBACK_IDENTITY=PASS"
)

# Read-only gate: target MTD must already be detached.
be10000_sysupgrade_check_detached_target_locked() (
    local target slot0 slot1 rc
    [ "$#" -eq 1 ] || return 1
    target="$1"

    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock || return 1
    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1
    [ "$slot0" != "$slot1" ] || return 1

    case "$target" in
        "$slot0"|"$slot1") ;;
        *) return 1 ;;
    esac

    rc=0
    be10000_install_ubi_for_mtd "$target" >/dev/null || rc=$?
    [ "$rc" -eq 1 ] || return 1

    be10000_install_check_inherited_lock || return 1
    echo "TARGET_MTD=$target"
    echo "SYSUPGRADE_TARGET_DETACHED=PASS"
)

# Partial read-only gate for current-slot upgrade.
be10000_sysupgrade_check_current_state_locked() (
    local running fallback slot0 slot1 work env_sha expected target
    local actual result
    [ "$#" -eq 7 ] || return 1
    running="$1"; fallback="$2"; slot0="$3"; slot1="$4"
    work="$5"; env_sha="$6"; expected="$7"

    case "$running:$fallback" in
        0:1) target="$slot0" ;;
        1:0) target="$slot1" ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock || return 1
    be10000_install_check_markers || return 1
    be10000_sysupgrade_check_fallback_identity_locked \
        "$running" "$fallback" "$slot0" "$slot1" || return 1
    be10000_install_check_env_verifier "$work" "$env_sha" || return 1
    actual="$(be10000_install_sha256 "$work/env-after.bin")" || return 1
    [ "$actual" = "$expected" ] || return 1

    be10000_sysupgrade_check_detached_target_locked "$target" || return 1
    be10000_install_check_inherited_lock || return 1
    echo "SYSUPGRADE_CURRENT_STATE=PASS"
)

# Recheck physical ENV against verified fallback snapshot.
be10000_sysupgrade_recheck_fallback_env_locked() (
    local running fallback slot0 slot1 work env_sha expected actual result fresh
    [ "$#" -eq 7 ] || return 1
    running="$1"; fallback="$2"; slot0="$3"; slot1="$4"
    work="$5"; env_sha="$6"; expected="$7"

    be10000_sysupgrade_check_current_state_locked "$@" || return 1

    umask 077
    fresh="$(mktemp -d /tmp/be10000-install.XXXXXX)" || return 1
    trap 'rm -rf -- "$fresh"' EXIT
    chmod 700 "$fresh" || return 1

    be10000_install_env_snapshot_locked \
        openwrt "$fresh" env-before.bin || return 1

    actual="$(be10000_install_sha256 "$fresh/env-before.bin")" || return 1
    [ "$actual" = "$expected" ] || return 1
    cmp -s "$work/env-after.bin" "$fresh/env-before.bin" || return 1

    result="$("$work/be10000-env-verify" check \
        "$fresh/env-before.bin" "$fallback $fallback 1 0 0 0")" || return 1
    printf '%s\n' "$result" | grep -Fxq 'ENV_CHECK=PASS' || return 1
    printf '%s\n' "$result" | grep -Fxq 'PERSISTENT_ENV_FLAGS=PASS' || return 1

    be10000_sysupgrade_check_current_state_locked "$@" || return 1
    echo "SYSUPGRADE_FALLBACK_ENV_RECHECK=PASS"
)

# Prepare a separate activation workspace without modifying ENV.
be10000_sysupgrade_prepare_reactivation_locked() (
    local work fresh fallback env_sha expected result
    [ "$#" -eq 5 ] || return 1
    work="$1"; fresh="$2"; fallback="$3"
    env_sha="$4"; expected="$5"

    case "$fallback" in 0|1) ;; *) return 1 ;; esac
    [ "$work" != "$fresh" ] || return 1
    be10000_install_check_inherited_lock || return 1
    be10000_install_check_env_verifier "$work" "$env_sha" || return 1
    be10000_install_check_env_verifier "$fresh" "$env_sha" || return 1

    [ "$(be10000_install_sha256 "$work/env-after.bin")" = "$expected" ] || return 1
    [ ! -e "$fresh/env-before.bin" ] && [ ! -L "$fresh/env-before.bin" ] || return 1
    [ ! -e "$fresh/env-after.bin" ] && [ ! -L "$fresh/env-after.bin" ] || return 1

    umask 077
    cp "$work/env-after.bin" "$fresh/env-before.bin" || return 1
    chmod 400 "$fresh/env-before.bin" || return 1
    [ "$(be10000_install_sha256 "$fresh/env-before.bin")" = "$expected" ] || return 1
    cmp -s "$work/env-after.bin" "$fresh/env-before.bin" || return 1
    result="$("$fresh/be10000-env-verify" check \
        "$fresh/env-before.bin" "$fallback $fallback 1 0 0 0")" || return 1
    printf '%s\n' "$result" | grep -Fxq 'PERSISTENT_ENV_FLAGS=PASS' || return 1
    be10000_install_check_inherited_lock || return 1
    echo "SYSUPGRADE_REACTIVATION_PREPARED=PASS"
)

# Internal reactivation backend; not yet connected to sysupgrade.
be10000_sysupgrade_reactivate_current_locked() (
    local running fallback slot0 slot1 work fresh env_sha expected
    local image_sha target marker record
    [ "$#" -eq 9 ] || return 1
    running="$1"; fallback="$2"; slot0="$3"; slot1="$4"
    work="$5"; fresh="$6"; env_sha="$7"; expected="$8"
    image_sha="$9"

    case "$running:$fallback" in
        0:1) target="$slot0" ;;
        1:0) target="$slot1" ;;
        *) return 1 ;;
    esac
    be10000_install_check_inherited_lock || return 1
    marker="$(be10000_install_write_marker_path)" || return 1
    record="$(be10000_install_write_marker_record "$target" "$image_sha")" || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "$record" ] || return 1

    be10000_sysupgrade_prepare_reactivation_locked "$work" "$fresh" "$fallback" "$env_sha" "$expected" || return 1
    be10000_sysupgrade_recheck_fallback_env_locked "$running" "$fallback" "$slot0" "$slot1" "$work" "$env_sha" "$expected" || return 1
    be10000_sysupgrade_env_cas_locked "$fallback" "$running" "$fallback $fallback 1 0 0 0" || return 1
    be10000_sysupgrade_verify_activation_locked "$fallback" "$running" "$fresh" "$env_sha" "$expected" || return 1

    echo "SYSUPGRADE_CURRENT_REACTIVATION=PASS"
    echo "REBOOT=NOT_PERFORMED"
)

# Pure decision model. Never performs a reboot.
be10000_sysupgrade_failure_action() (
    local mode state
    [ "$#" -eq 2 ] || return 1
    mode="$1"; state="$2"

    case "$mode" in
        alternate|current) ;;
        *) return 1 ;;
    esac

    case "$mode:$state" in
        *:env-uncertain|*:unknown)
            echo HOLD
            ;;
        *:prewrite-verified)
            echo BOOT_ORIGINAL
            ;;
        alternate:nand-failed-env-verified)
            echo BOOT_ORIGINAL
            ;;
        current:fallback-verified|current:nand-failed-fallback-verified)
            echo BOOT_FALLBACK
            ;;
        *:activation-verified)
            echo BOOT_TRIAL
            ;;
        *)
            echo HOLD
            ;;
    esac
)

# Managed sysupgrade reservation in volatile storage.
be10000_sysupgrade_reservation_path() {
    printf '%s\n' /tmp/be10000-sysupgrade-pending
}

be10000_sysupgrade_check_reservation_clear() (
    local marker
    [ "$#" -eq 0 ] || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    marker="$(be10000_sysupgrade_reservation_path)" || return 1
    [ ! -e "$marker" ] || return 1
    [ ! -L "$marker" ] || return 1
    echo "SYSUPGRADE_RESERVATION_CLEAR=PASS"
)

be10000_sysupgrade_create_reservation_locked() (
    local mode active target digest token marker
    [ "$#" -eq 5 ] || return 1
    mode="$1"; active="$2"; target="$3"
    digest="$4"; token="$5"

    case "$mode:$active:$target" in
        alternate:0:1|alternate:1:0) ;;
        current:0:0|current:1:1) ;;
        *) return 1 ;;
    esac

    case "$digest" in ''|*[!0-9a-f]*) return 1 ;; esac
    case "$token" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#digest}" -eq 64 ] || return 1
    [ "${#token}" -eq 32 ] || return 1

    be10000_install_check_ram_tmp || return 1
    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1
    be10000_sysupgrade_check_reservation_clear || return 1
    marker="$(be10000_sysupgrade_reservation_path)" || return 1

    umask 077
    set -C
    printf 'FORMAT=1\nMODE=%s\nACTIVE=%s\nTARGET=%s\nIMAGE_SHA256=%s\nTOKEN=%s\n' \
        "$mode" "$active" "$target" "$digest" "$token" > "$marker" || return 1

    echo "SYSUPGRADE_RESERVATION_CREATED=PASS"
)

be10000_sysupgrade_verify_reservation_locked() (
    local mode active target digest token marker
    [ "$#" -eq 5 ] || return 1
    mode="$1"; active="$2"; target="$3"
    digest="$4"; token="$5"

    case "$mode:$active:$target" in
        alternate:0:1|alternate:1:0|current:0:0|current:1:1) ;;
        *) return 1 ;;
    esac
    case "$digest" in ''|*[!0-9a-f]*) return 1 ;; esac
    case "$token" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#digest}" -eq 64 ] || return 1
    [ "${#token}" -eq 32 ] || return 1

    be10000_install_check_inherited_lock >&2 || return 1
    marker="$(be10000_sysupgrade_reservation_path)" || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%g:%a:%h' "$marker")" = 0:0:600:1 ] || return 1

    printf 'FORMAT=1\nMODE=%s\nACTIVE=%s\nTARGET=%s\nIMAGE_SHA256=%s\nTOKEN=%s\n' \
        "$mode" "$active" "$target" "$digest" "$token" |
        cmp -s - "$marker" || return 1

    echo "SYSUPGRADE_RESERVATION_VERIFIED=PASS"
)

# Caller must establish safe cancellation or verified completion.
be10000_sysupgrade_clear_reservation_locked() (
    local marker
    [ "$#" -eq 5 ] || return 1

    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1

    be10000_sysupgrade_verify_reservation_locked \
        "$@" || return 1

    marker="$(be10000_sysupgrade_reservation_path)" || return 1
    rm "$marker" || return 1

    be10000_sysupgrade_check_reservation_clear || return 1
    echo "SYSUPGRADE_RESERVATION_RELEASED=PASS"
)

# Read-only preflight before stopping services.
be10000_sysupgrade_preflight_locked() (
    local current state active target mode
    [ "$#" -eq 1 ] || return 1
    current="$1"
    case "$current" in 0|1) ;; *) return 1 ;; esac

    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_check_reservation_clear >&2 || return 1
    be10000_install_check_write_marker_clear >&2 || return 1
    be10000_install_check_ram_tmp >&2 || return 1

    state="$(be10000_install_preflight_locked)" || return 1
    [ "$(printf '%s\n' "$state" | sed -n 's/^SYSTEM=//p')" = openwrt ] || return 1
    active="$(printf '%s\n' "$state" | sed -n 's/^ACTIVE_SLOT=//p')" || return 1
    case "$active" in 0|1) ;; *) return 1 ;; esac

    target="$(be10000_sysupgrade_select_slot "$active" "$current")" || return 1
    if [ "$current" = 1 ]; then mode=current; else mode=alternate; fi
    case "$mode:$active:$target" in
        alternate:0:1|alternate:1:0|current:0:0|current:1:1) ;;
        *) return 1 ;;
    esac

    printf '%s\n' "$state"
    printf 'UPGRADE_MODE=%s\nUPGRADE_TARGET_SLOT=%s\n' "$mode" "$target"
)

be10000_sysupgrade_validate_input_locked() (
    local image force before after rc
    [ "$#" -eq 2 ] || return 1
    image="$1"; force="$2"
    case "$force" in 0|1) ;; *) return 1 ;; esac

    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_ram_tmp >&2 || return 1
    # Accept native sysupgrade image names without an extra
    # public staging copy. Keep the private transaction copy.
    case "$image" in
        /tmp/?*) ;;
        *) return 1 ;;
    esac

    [ -f "$image" ] && [ ! -L "$image" ] || return 1
    [ -s "$image" ] || return 1

    # Native sysupgrade supplies a resolved absolute path.
    [ "$(readlink -f "$image")" = "$image" ] || return 1

    [ "$(stat -c '%u:%h' "$image")" = 0:1 ] || return 1
    [ "$(stat -c '%d' "$image")" = "$(stat -c '%d' /tmp)" ] || return 1

    before="$(sha256sum < "$image")" || return 1
    before="${before%% *}"
    rc=0
    /usr/sbin/be10000-ubi-verify check-sysupgrade "$image" >&2 || rc=$?

    case "$rc:$force" in
        0:0|0:1|1:1) ;;
        *) return 1 ;;
    esac

    after="$(sha256sum < "$image")" || return 1
    after="${after%% *}"
    [ "$before" = "$after" ] || return 1
    printf '%s\n' "$after"
)

be10000_sysupgrade_stage_image_locked() (
    local image force work digest copy rc
    [ "$#" -eq 3 ] || return 1
    image="$1"; force="$2"; work="$3"
    be10000_install_check_inherited_lock >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1

    digest="$(be10000_sysupgrade_validate_input_locked "$image" "$force")" || return 1
    copy="$work/sysupgrade.img"
    [ ! -e "$copy" ] && [ ! -L "$copy" ] || return 1
    umask 077
    set -C
    cat "$image" > "$copy" || return 1
    chmod 400 "$copy" || return 1
    [ "$(be10000_install_sha256 "$copy")" = "$digest" ] || return 1
    rc="$(sha256sum < "$image")" || return 1
    [ "${rc%% *}" = "$digest" ] || return 1

    rc=0
    /usr/sbin/be10000-ubi-verify check-sysupgrade "$copy" >&2 || rc=$?
    case "$rc:$force" in 0:0|0:1|1:1) ;; *) return 1 ;; esac
    [ "$(be10000_install_sha256 "$copy")" = "$digest" ] || return 1
    printf '%s\n' "$digest"
)

be10000_sysupgrade_create_workspace_locked() (
    local work
    [ "$#" -eq 0 ] || return 1
    [ "$(id -u)" = 0 ] || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_check_reservation_clear >&2 || return 1
    be10000_install_check_markers >&2 || return 1
    be10000_install_check_write_marker_clear >&2 || return 1
    be10000_install_check_ram_tmp >&2 || return 1

    umask 077
    work="$(mktemp -d /tmp/be10000-install.XXXXXXXX)" || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1

    if [ "$(stat -c '%u:%g:%a' "$work")" != 0:0:700 ] ||
       [ "$(stat -c '%d' "$work")" != "$(stat -c '%d' /tmp)" ]; then
        rmdir "$work" || return 1
        return 1
    fi

    printf '%s\n' "$work"
)

be10000_sysupgrade_stage_backup_locked() (
    local backup work digest copy
    [ "$#" -eq 2 ] || return 1
    backup="$1"; work="$2"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_ram_tmp >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1

    copy="$work/sysupgrade.tgz"
    [ ! -e "$copy" ] && [ ! -L "$copy" ] || return 1
    if [ -z "$backup" ]; then
        printf '%s\n' NONE
        return 0
    fi

    [ "$backup" = /tmp/sysupgrade.tgz ] || return 1
    [ -f "$backup" ] && [ ! -L "$backup" ] || return 1
    [ "$(stat -c '%u:%h' "$backup")" = 0:1 ] || return 1
    digest="$(be10000_install_sha256 "$backup")" || return 1
    be10000_sysupgrade_check_backup "$backup" >&2 || return 1

    umask 077
    set -C
    cat "$backup" > "$copy" || return 1
    chmod 400 "$copy" || return 1
    be10000_sysupgrade_check_backup "$copy" >&2 || return 1
    [ "$(be10000_install_sha256 "$copy")" = "$digest" ] || return 1
    [ "$(be10000_install_sha256 "$backup")" = "$digest" ] || return 1
    printf '%s\n' "$digest"
)

be10000_sysupgrade_stage_env_locked() (
    local work expected source copy
    [ "$#" -eq 2 ] || return 1
    work="$1"; expected="$2"
    source=/usr/sbin/be10000-env-verify
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_ram_tmp >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1

    case "$expected" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#expected}" -eq 64 ] || return 1
    [ -f "$source" ] && [ ! -L "$source" ] && [ -x "$source" ] || return 1
    [ "$(be10000_install_sha256 "$source")" = "$expected" ] || return 1

    copy="$work/be10000-env-verify"
    [ ! -e "$copy" ] && [ ! -L "$copy" ] || return 1
    umask 077
    set -C
    cat "$source" > "$copy" || return 1
    chmod 500 "$copy" || return 1
    be10000_install_check_env_verifier "$work" "$expected" >&2 || return 1
    printf '%s\n' "$expected"
)

# Cleanup before reservation or after verified cancellation.
be10000_sysupgrade_cleanup_preparation_locked() (
    local work name file
    [ "$#" -eq 1 ] || return 1
    work="$1"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_markers >&2 || return 1
    be10000_install_check_write_marker_clear >&2 || return 1
    be10000_sysupgrade_check_reservation_clear >&2 || return 1

    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1

    for name in sysupgrade.img sysupgrade.tgz context identity manifest \
        be10000-env-verify env-before.bin; do
        file="$work/$name"
        [ ! -L "$file" ] || return 1
        [ ! -e "$file" ] || [ -f "$file" ] || return 1
    done

    rm -f "$work/sysupgrade.img" "$work/sysupgrade.tgz" \
        "$work/context" "$work/identity" "$work/manifest" "$work/be10000-env-verify" \
        "$work/env-before.bin" || return 1
    rmdir "$work" || return 1
    echo "SYSUPGRADE_PREPARATION_CLEANUP=PASS"
)

be10000_sysupgrade_write_context_locked() (
    local work mode active target image backup env verifier token value
    [ "$#" -eq 9 ] || return 1
    work="$1"; mode="$2"; active="$3"; target="$4"
    image="$5"; backup="$6"; env="$7"; verifier="$8"; token="$9"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_check_reservation_clear >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    case "$mode:$active:$target" in
        alternate:0:1|alternate:1:0|current:0:0|current:1:1) ;;
        *) return 1 ;;
    esac
    for value in "$image" "$env" "$verifier"; do
        case "$value" in ''|*[!0-9a-f]*) return 1 ;; esac
        [ "${#value}" -eq 64 ] || return 1
    done
    if [ "$backup" != NONE ]; then
        case "$backup" in ''|*[!0-9a-f]*) return 1 ;; esac
        [ "${#backup}" -eq 64 ] || return 1
    fi
    case "$token" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#token}" -eq 32 ] || return 1
    [ ! -e "$work/context" ] && [ ! -L "$work/context" ] || return 1
    umask 077
    set -C
    printf 'FORMAT=1\nMODE=%s\nACTIVE=%s\nTARGET=%s\nIMAGE_SHA256=%s\nBACKUP_SHA256=%s\nENV_SHA256=%s\nVERIFIER_SHA256=%s\nTOKEN=%s\n' \
        "$mode" "$active" "$target" "$image" "$backup" \
        "$env" "$verifier" "$token" > "$work/context" || return 1
    chmod 400 "$work/context" || return 1
    be10000_install_sha256 "$work/context"
)

be10000_sysupgrade_write_identity_locked() (
    local work active slot0 slot1 flags force
    [ "$#" -eq 6 ] || return 1
    work="$1"; active="$2"; slot0="$3"; slot1="$4"
    flags="$5"; force="$6"

    case "$active:$force" in 0:0|0:1|1:0|1:1) ;; *) return 1 ;; esac
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_check_reservation_clear >&2 || return 1
    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" >&2 || return 1

    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1
    [ ! -e "$work/identity" ] && [ ! -L "$work/identity" ] || return 1

    umask 077
    set -C
    printf 'FORMAT=1\nACTIVE=%s\nSLOT0_MTD=%s\nSLOT1_MTD=%s\nBOOT_FLAGS=%s\nFORCE=%s\n' \
        "$active" "$slot0" "$slot1" "$flags" "$force" \
        > "$work/identity" || return 1
    chmod 400 "$work/identity" || return 1
    be10000_install_sha256 "$work/identity"
)

be10000_sysupgrade_bind_context_locked() (
    local work name file
    [ "$#" -eq 1 ] || return 1
    work="$1"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_check_reservation_clear >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1
    cd "$work" || return 1
    for name in context identity; do
        [ -f "$name" ] && [ ! -L "$name" ] || return 1
        [ "$(stat -c '%u:%g:%a:%h' "$name")" = 0:0:400:1 ] || return 1
    done
    [ ! -e manifest ] && [ ! -L manifest ] || return 1
    umask 077
    set -C
    sha256sum context identity > manifest || return 1
    chmod 400 manifest || return 1
    sha256sum -c manifest >&2 || return 1
    be10000_install_sha256 "$work/manifest"
)

be10000_sysupgrade_prepare_context_locked() (
    local image backup current force verifier work state
    local active target mode slot0 slot1 flags ih bh eh token mh
    [ "$#" -eq 5 ] || return 1
    image="$1"; backup="$2"; current="$3"; force="$4"; verifier="$5"

    state="$(be10000_sysupgrade_preflight_locked "$current")" || return 1
    active="$(printf '%s\n' "$state" | sed -n 's/^ACTIVE_SLOT=//p')"
    target="$(printf '%s\n' "$state" | sed -n 's/^UPGRADE_TARGET_SLOT=//p')"
    mode="$(printf '%s\n' "$state" | sed -n 's/^UPGRADE_MODE=//p')"
    flags="$(printf '%s\n' "$state" | sed -n 's/^BOOT_FLAGS=//p')"
    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1
    work="$(be10000_sysupgrade_create_workspace_locked)" || return 1
    trap 'be10000_sysupgrade_cleanup_preparation_locked "$work" >&2' EXIT

    ih="$(be10000_sysupgrade_stage_image_locked "$image" "$force" "$work")" || return 1
    bh="$(be10000_sysupgrade_stage_backup_locked "$backup" "$work")" || return 1
    be10000_sysupgrade_validate_private_image_locked \
        "$work" "$ih" "$force" "$bh" >&2 || return 1
    be10000_sysupgrade_stage_env_locked "$work" "$verifier" >&2 || return 1
    eh="$(be10000_sysupgrade_capture_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$verifier")" || return 1
    token="$(hexdump -n 16 -v -e '1/1 "%02x"' /dev/urandom)" || return 1
    be10000_sysupgrade_write_context_locked "$work" "$mode" "$active" "$target" "$ih" "$bh" "$eh" "$verifier" "$token" >&2 || return 1
    be10000_sysupgrade_write_identity_locked "$work" "$active" "$slot0" "$slot1" "$flags" "$force" >&2 || return 1
    mh="$(be10000_sysupgrade_bind_context_locked "$work")" || return 1
    be10000_sysupgrade_create_reservation_locked "$mode" "$active" "$target" "$ih" "$token" >&2 || return 1
    trap - EXIT
    be10000_sysupgrade_verify_reservation_locked "$mode" "$active" "$target" "$ih" "$token" >&2 || return 1
    printf 'WORK=%s\nMANIFEST_SHA256=%s\nTOKEN=%s\n' "$work" "$mh" "$token"
)

be10000_sysupgrade_verify_context_integrity_locked() (
    local work expected name
    [ "$#" -eq 2 ] || return 1
    work="$1"; expected="$2"
    be10000_install_check_inherited_lock >&2 || return 1
    case "$expected" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#expected}" -eq 64 ] || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1
    cd "$work" || return 1
    for name in manifest context identity; do
        [ -f "$name" ] && [ ! -L "$name" ] || return 1
        [ "$(stat -c '%u:%g:%a:%h' "$name")" = 0:0:400:1 ] || return 1
    done
    [ "$(stat -c '%s' manifest)" -eq 149 ] || return 1
    [ "$(be10000_install_sha256 manifest)" = "$expected" ] || return 1
    sha256sum context identity | cmp - manifest || return 1
    echo "SYSUPGRADE_CONTEXT_INTEGRITY=PASS"
)

be10000_sysupgrade_verify_artifacts_locked() (
    local work image backup env verifier name digest
    [ "$#" -eq 5 ] || return 1
    work="$1"; image="$2"; backup="$3"; env="$4"; verifier="$5"
    be10000_install_check_inherited_lock >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1
    cd "$work" || return 1

    for name in sysupgrade.img env-before.bin sysupgrade.tgz; do
        case "$name" in
            sysupgrade.img) digest="$image" ;;
            env-before.bin) digest="$env" ;;
            sysupgrade.tgz) digest="$backup" ;;
        esac
        if [ "$digest" = NONE ] && [ "$name" = sysupgrade.tgz ]; then
            [ ! -e "$name" ] && [ ! -L "$name" ] || return 1
            continue
        fi
        case "$digest" in ''|*[!0-9a-f]*) return 1 ;; esac
        [ "${#digest}" -eq 64 ] || return 1
        [ -f "$name" ] && [ ! -L "$name" ] && [ -s "$name" ] || return 1
        [ "$(stat -c '%u:%g:%a:%h' "$name")" = 0:0:400:1 ] || return 1
        [ "$(be10000_install_sha256 "$name")" = "$digest" ] || return 1
    done
    [ "$(stat -c '%s' env-before.bin)" = 524288 ] || return 1
    [ "$(stat -c '%g:%h' be10000-env-verify)" = 0:1 ] || return 1
    be10000_install_check_env_verifier "$work" "$verifier" >&2 || return 1
    echo "SYSUPGRADE_ARTIFACT_INTEGRITY=PASS"
)

be10000_sysupgrade_verify_context_values_locked() (
    local work expected mode active target image backup env verifier token value
    [ "$#" -eq 10 ] || return 1
    work="$1"; expected="$2"; mode="$3"; active="$4"; target="$5"
    image="$6"; backup="$7"; env="$8"; verifier="$9"; token="${10}"
    be10000_sysupgrade_verify_context_integrity_locked \
        "$work" "$expected" >&2 || return 1

    case "$mode:$active:$target" in
        alternate:0:1|alternate:1:0|current:0:0|current:1:1) ;;
        *) return 1 ;;
    esac
    case "$token" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#token}" -eq 32 ] || return 1
    for value in "$image" "$env" "$verifier"; do
        case "$value" in ''|*[!0-9a-f]*) return 1 ;; esac
        [ "${#value}" -eq 64 ] || return 1
    done
    printf 'FORMAT=1\nMODE=%s\nACTIVE=%s\nTARGET=%s\nIMAGE_SHA256=%s\nBACKUP_SHA256=%s\nENV_SHA256=%s\nVERIFIER_SHA256=%s\nTOKEN=%s\n' \
        "$mode" "$active" "$target" "$image" "$backup" \
        "$env" "$verifier" "$token" | cmp - "$work/context" || return 1

    be10000_sysupgrade_verify_reservation_locked \
        "$mode" "$active" "$target" "$image" "$token" >&2 || return 1
    be10000_sysupgrade_verify_artifacts_locked \
        "$work" "$image" "$backup" "$env" "$verifier" >&2 || return 1
    echo "SYSUPGRADE_CONTEXT_VALUES=PASS"
)

be10000_sysupgrade_verify_identity_locked() (
    local work expected active slot0 slot1 flags force
    [ "$#" -eq 7 ] || return 1
    work="$1"; expected="$2"; active="$3"
    slot0="$4"; slot1="$5"; flags="$6"; force="$7"

    case "$active:$force" in
        0:0|0:1|1:0|1:1) ;;
        *) return 1 ;;
    esac
    be10000_sysupgrade_verify_context_integrity_locked \
        "$work" "$expected" >&2 || return 1

    printf 'FORMAT=1\nACTIVE=%s\nSLOT0_MTD=%s\nSLOT1_MTD=%s\nBOOT_FLAGS=%s\nFORCE=%s\n' \
        "$active" "$slot0" "$slot1" "$flags" "$force" |
        cmp - "$work/identity" || return 1

    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    echo "SYSUPGRADE_IDENTITY=PASS"
)

be10000_sysupgrade_read_field() (
    local work file key
    [ "$#" -eq 3 ] || return 1
    work="$1"; file="$2"; key="$3"
    case "$file:$key" in
        context:FORMAT|context:MODE|context:ACTIVE|context:TARGET|\
        context:IMAGE_SHA256|context:BACKUP_SHA256|context:ENV_SHA256|\
        context:VERIFIER_SHA256|context:TOKEN|identity:FORMAT|\
        identity:ACTIVE|identity:SLOT0_MTD|identity:SLOT1_MTD|\
        identity:BOOT_FLAGS|identity:FORCE) ;;
        *) return 1 ;;
    esac
    be10000_install_check_inherited_lock >&2 || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1
    [ -f "$work/$file" ] && [ ! -L "$work/$file" ] || return 1
    [ "$(stat -c '%u:%g:%a:%h' "$work/$file")" = 0:0:400:1 ] || return 1
    [ "$(stat -c '%s' "$work/$file")" -le 2048 ] || return 1
    awk -v key="$key" '
        index($0,key "=")==1 { n++; v=substr($0,length(key)+2) }
        END { if(n!=1 || v=="") exit 1; print v }
    ' "$work/$file"
)

be10000_sysupgrade_accept_context_locked() (
    local work expected token mode active target ih bh eh vh
    local slot0 slot1 flags force
    [ "$#" -eq 3 ] || return 1
    work="$1"; expected="$2"; token="$3"

    be10000_sysupgrade_verify_context_integrity_locked \
        "$work" "$expected" >&2 || return 1
    mode="$(be10000_sysupgrade_read_field "$work" context MODE)" || return 1
    active="$(be10000_sysupgrade_read_field "$work" context ACTIVE)" || return 1
    target="$(be10000_sysupgrade_read_field "$work" context TARGET)" || return 1
    ih="$(be10000_sysupgrade_read_field "$work" context IMAGE_SHA256)" || return 1
    bh="$(be10000_sysupgrade_read_field "$work" context BACKUP_SHA256)" || return 1
    eh="$(be10000_sysupgrade_read_field "$work" context ENV_SHA256)" || return 1
    vh="$(be10000_sysupgrade_read_field "$work" context VERIFIER_SHA256)" || return 1
    slot0="$(be10000_sysupgrade_read_field "$work" identity SLOT0_MTD)" || return 1
    slot1="$(be10000_sysupgrade_read_field "$work" identity SLOT1_MTD)" || return 1
    flags="$(be10000_sysupgrade_read_field "$work" identity BOOT_FLAGS)" || return 1
    force="$(be10000_sysupgrade_read_field "$work" identity FORCE)" || return 1

    be10000_sysupgrade_verify_context_values_locked \
        "$work" "$expected" "$mode" "$active" "$target" \
        "$ih" "$bh" "$eh" "$vh" "$token" >&2 || return 1
    be10000_sysupgrade_verify_identity_locked \
        "$work" "$expected" "$active" "$slot0" "$slot1" \
        "$flags" "$force" >&2 || return 1
    echo "SYSUPGRADE_CONTEXT_ACCEPTED=PASS"
)

be10000_sysupgrade_recheck_prepared_env_locked() (
    local active slot0 slot1 flags work vh eh
    [ "$#" -eq 7 ] || return 1
    active="$1"; slot0="$2"; slot1="$3"; flags="$4"
    work="$5"; vh="$6"; eh="$7"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_markers >&2 || return 1
    be10000_install_check_write_marker_clear >&2 || return 1
    be10000_install_check_env_verifier "$work" "$vh" >&2 || return 1
    [ "$(be10000_install_sha256 "$work/env-before.bin")" = "$eh" ] || return 1
    [ ! -e "$work/env-after.bin" ] && [ ! -L "$work/env-after.bin" ] || return 1

    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    be10000_install_env_snapshot_locked \
        openwrt "$work" env-after.bin >&2 || return 1
    [ "$(be10000_install_sha256 "$work/env-after.bin")" = "$eh" ] || return 1
    cmp -s "$work/env-before.bin" "$work/env-after.bin" || return 1
    be10000_sysupgrade_check_identity_locked \
        "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    rm "$work/env-after.bin" || return 1
    echo "SYSUPGRADE_PREPARED_ENV_UNCHANGED=PASS"
)

# Caller must guarantee that destructive execution has not started.
be10000_sysupgrade_cancel_preparation_locked() (
    local work expected token mode active target ih eh vh slot0 slot1 flags
    [ "$#" -eq 3 ] || return 1
    work="$1"; expected="$2"; token="$3"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_check_markers >&2 || return 1
    be10000_install_check_write_marker_clear >&2 || return 1
    be10000_sysupgrade_accept_context_locked \
        "$work" "$expected" "$token" >&2 || return 1

    mode="$(be10000_sysupgrade_read_field "$work" context MODE)" || return 1
    active="$(be10000_sysupgrade_read_field "$work" context ACTIVE)" || return 1
    target="$(be10000_sysupgrade_read_field "$work" context TARGET)" || return 1
    ih="$(be10000_sysupgrade_read_field "$work" context IMAGE_SHA256)" || return 1
    eh="$(be10000_sysupgrade_read_field "$work" context ENV_SHA256)" || return 1
    vh="$(be10000_sysupgrade_read_field "$work" context VERIFIER_SHA256)" || return 1
    slot0="$(be10000_sysupgrade_read_field "$work" identity SLOT0_MTD)" || return 1
    slot1="$(be10000_sysupgrade_read_field "$work" identity SLOT1_MTD)" || return 1
    flags="$(be10000_sysupgrade_read_field "$work" identity BOOT_FLAGS)" || return 1

    be10000_sysupgrade_recheck_prepared_env_locked \
        "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" >&2 || return 1
    be10000_sysupgrade_clear_reservation_locked \
        "$mode" "$active" "$target" "$ih" "$token" >&2 || return 1
    be10000_sysupgrade_cleanup_preparation_locked "$work" >&2 || return 1
    echo "SYSUPGRADE_PREPARATION_CANCELLED=PASS"
)

be10000_sysupgrade_validate_private_image_locked() (
    local work expected force backup result valid forceable allow_backup
    local parsed field field_type
    [ "$#" -eq 4 ] || return 1
    work="$1"; expected="$2"; force="$3"; backup="$4"
    be10000_install_check_inherited_lock >&2 || return 1
    case "$force" in 0|1) ;; *) return 1 ;; esac
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    [ "${work%/*}" = /tmp ] || return 1
    [ -d "$work" ] && [ ! -L "$work" ] || return 1
    [ "$(stat -c '%u:%g:%a' "$work")" = 0:0:700 ] || return 1
    [ "$(stat -c '%d' "$work")" = "$(stat -c '%d' /tmp)" ] || return 1
    [ -f "$work/sysupgrade.img" ] && [ ! -L "$work/sysupgrade.img" ] || return 1
    [ "$(stat -c '%u:%g:%a:%h' "$work/sysupgrade.img")" = 0:0:400:1 ] || return 1
    [ "$(be10000_install_sha256 "$work/sysupgrade.img")" = "$expected" ] || return 1
    result="$(/usr/libexec/validate_firmware_image "$work/sysupgrade.img")" || return 1
    . /usr/share/libubox/jshn.sh
    [ -n "$result" ] || return 1
    [ "${#result}" -le 16384 ] || return 1
    json_init || return 1
    parsed="$(jshn -r "$result")" || return 1
    [ -n "$parsed" ] || return 1
    eval "$parsed" || return 1

    for field in valid forceable allow_backup; do
        json_get_type field_type "$field" || return 1
        [ "$field_type" = boolean ] || return 1
    done
    json_get_var valid valid || return 1
    json_get_var forceable forceable || return 1
    json_get_var allow_backup allow_backup || return 1
    be10000_sysupgrade_validation_policy \
        "$valid" "$forceable" "$allow_backup" "$force" "$backup" || return 1
    [ "$(be10000_install_sha256 "$work/sysupgrade.img")" = "$expected" ] || return 1
    echo "SYSUPGRADE_PRIVATE_IMAGE_VALIDATION=PASS"
)

be10000_sysupgrade_validation_policy() (
    local valid forceable allow_backup force backup
    [ "$#" -eq 5 ] || return 1
    valid="$1"; forceable="$2"; allow_backup="$3"
    force="$4"; backup="$5"
    case "$valid:$forceable:$allow_backup:$force" in
        [01]:[01]:[01]:[01]) ;; *) return 1 ;;
    esac
    if [ "$backup" != NONE ]; then
        case "$backup" in ''|*[!0-9a-f]*) return 1 ;; esac
        [ "${#backup}" -eq 64 ] || return 1
        [ "$allow_backup" = 1 ] || return 1
    fi
    [ "$valid" = 1 ] && return 0
    [ "$forceable" = 1 ] && [ "$force" = 1 ]
)


# J7-A: non-destructive RAMFS admission. No NAND/ENV writes or reboot.
be10000_sysupgrade_ramfs_result_fd() (
    local flags
    [ -p /proc/self/fd/8 ] || return 1
    flags="$(awk '$1=="flags:" {n++; v=$2} END {if(n!=1 || v !~ /^0[0-7]+$/) exit 1; print v}' /proc/self/fdinfo/8)" || return 1
    [ "${#flags}" -le 12 ] || return 1
    [ "$((flags & 3))" -eq 1 ] || return 1
)

be10000_sysupgrade_ramfs_mounts() (
    awk '
        $5=="/" {
            n++; sep=0
            for(i=7;i<=NF;i++) if($i=="-"){sep=i; break}
            if(!sep || $(sep+1)!="tmpfs" || $6 !~ /(^|,)rw(,|$)/) bad=1
        }
        END {exit !(n==1 && !bad)}
    ' /proc/self/mountinfo || return 1
    be10000_install_check_ram_tmp || return 1
)

# Use the exact private image already validated before service shutdown.
# Full policy/backup validation is bound by the manifest; repeat structural gate.
be10000_sysupgrade_ramfs_check_image_locked() (
    local work expected force rc
    [ "$#" -eq 3 ] || return 1
    work="$1"; expected="$2"; force="$3"
    [ "$(be10000_install_sha256 "$work/sysupgrade.img")" = "$expected" ] || return 1
    rc=0
    /usr/sbin/be10000-ubi-verify check-sysupgrade "$work/sysupgrade.img" >&2 || rc=$?
    case "$rc:$force" in 0:0|0:1|1:1) ;; *) return 1 ;; esac
    [ "$(be10000_install_sha256 "$work/sysupgrade.img")" = "$expected" ] || return 1
)

# Output is a canonical admission record, not a reboot authorization.
# The caller must not evaluate it as shell code.
be10000_sysupgrade_ramfs_accept_locked() (
    local work mh token suffix mode active target ih bh eh vh slot0 slot1 flags force current target_mtd
    [ "$#" -eq 3 ] || return 1
    work="$1"; mh="$2"; token="$3"
    [ "${BE10000_MANAGED_UPGRADE:-0}" = 1 ] || return 1
    [ "$(id -u)" = 0 ] || return 1
    case "$work" in /tmp/be10000-install.*) ;; *) return 1 ;; esac
    suffix="${work#/tmp/be10000-install.}"
    case "$suffix" in ''|*[!0-9A-Za-z]*) return 1 ;; esac
    [ "${#suffix}" -eq 8 ] || return 1
    case "$mh:$token" in *[!0-9a-f:]*) return 1 ;; esac
    [ "${#mh}" -eq 64 ] && [ "${#token}" -eq 32 ] || return 1
    case "$mh$token" in *[!0-9a-f]*) return 1 ;; esac
    current="${UPGRADE_OPT_USE_CURR_PART-0}"
    case "$current" in 0|1) ;; *) return 1 ;; esac
    be10000_sysupgrade_ramfs_mounts >&2 || return 1
    be10000_sysupgrade_ramfs_result_fd || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_accept_context_locked "$work" "$mh" "$token" >&2 || return 1
    mode="$(be10000_sysupgrade_read_field "$work" context MODE)" || return 1
    active="$(be10000_sysupgrade_read_field "$work" context ACTIVE)" || return 1
    target="$(be10000_sysupgrade_read_field "$work" context TARGET)" || return 1
    ih="$(be10000_sysupgrade_read_field "$work" context IMAGE_SHA256)" || return 1
    bh="$(be10000_sysupgrade_read_field "$work" context BACKUP_SHA256)" || return 1
    eh="$(be10000_sysupgrade_read_field "$work" context ENV_SHA256)" || return 1
    vh="$(be10000_sysupgrade_read_field "$work" context VERIFIER_SHA256)" || return 1
    slot0="$(be10000_sysupgrade_read_field "$work" identity SLOT0_MTD)" || return 1
    slot1="$(be10000_sysupgrade_read_field "$work" identity SLOT1_MTD)" || return 1
    flags="$(be10000_sysupgrade_read_field "$work" identity BOOT_FLAGS)" || return 1
    force="$(be10000_sysupgrade_read_field "$work" identity FORCE)" || return 1
    case "$mode:$current:$active:$target" in
        alternate:0:0:1|alternate:0:1:0|current:1:0:0|current:1:1:1) ;;
        *) return 1 ;;
    esac
    case "$target" in 0) target_mtd="$slot0" ;; 1) target_mtd="$slot1" ;; *) return 1 ;; esac
    be10000_install_check_physical_layout "$target_mtd" >&2 || return 1
    be10000_sysupgrade_ramfs_check_image_locked "$work" "$ih" "$force" || return 1
    be10000_sysupgrade_recheck_prepared_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" >&2 || return 1
    # Recheck the bound files/reservation after the read-only physical checks.
    be10000_sysupgrade_accept_context_locked "$work" "$mh" "$token" >&2 || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    printf 'FORMAT=1\nMODE=%s\nACTIVE=%s\nTARGET=%s\nSLOT0_MTD=%s\nSLOT1_MTD=%s\nTARGET_MTD=%s\nBOOT_FLAGS=%s\nFORCE=%s\nIMAGE_SHA256=%s\nBACKUP_SHA256=%s\nENV_SHA256=%s\nVERIFIER_SHA256=%s\n' \
        "$mode" "$active" "$target" "$slot0" "$slot1" "$target_mtd" "$flags" "$force" "$ih" "$bh" "$eh" "$vh"
)


# J7-B: alternate-slot orchestration; not connected to platform yet.
# Only this terminal function writes the R8 result channel.
be10000_sysupgrade_emit_result_locked() (
    local mode state mh token action
    [ "$#" -eq 4 ] || return 1
    mode="$1"; state="$2"; mh="$3"; token="$4"
    case "$mh$token" in *[!0-9a-f]*) return 1 ;; esac
    [ "${#mh}" -eq 64 ] && [ "${#token}" -eq 32 ] || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_ramfs_result_fd || return 1
    action="$(be10000_sysupgrade_failure_action "$mode" "$state")" || return 1
    case "$action" in BOOT_ORIGINAL|BOOT_FALLBACK|BOOT_TRIAL) ;; *) return 1 ;; esac
    printf 'VERSION=1\nTOKEN=%s\nMANIFEST_SHA256=%s\nMODE=%s\nSTATE=%s\nACTION=%s\n' \
        "$token" "$mh" "$mode" "$state" "$action" >&8
)

# Fresh physical snapshot in a separate workspace; never overwrite bound ENV.
be10000_sysupgrade_recheck_bound_env_locked() (
    local active slot0 slot1 flags work vh eh fresh result
    [ "$#" -eq 7 ] || return 1
    active="$1"; slot0="$2"; slot1="$3"; flags="$4"
    work="$5"; vh="$6"; eh="$7"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_check_identity_locked "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    be10000_install_check_env_verifier "$work" "$vh" >&2 || return 1
    [ "$(be10000_install_sha256 "$work/env-before.bin")" = "$eh" ] || return 1
    umask 077
    fresh="$(mktemp -d /tmp/be10000-install.XXXXXXXX)" || return 1
    trap 'be10000_install_cleanup_workspace "$fresh" >&2' EXIT
    be10000_install_env_snapshot_locked openwrt "$fresh" env-before.bin >&2 || return 1
    [ "$(be10000_install_sha256 "$fresh/env-before.bin")" = "$eh" ] || return 1
    cmp -s "$work/env-before.bin" "$fresh/env-before.bin" || return 1
    result="$("$work/be10000-env-verify" check "$fresh/env-before.bin" "$flags")" || return 1
    printf '%s\n' "$result" | grep -Fxq ENV_CHECK=PASS || return 1
    printf '%s\n' "$result" | grep -Fxq PERSISTENT_ENV_FLAGS=PASS || return 1
    be10000_sysupgrade_check_identity_locked "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_cleanup_workspace "$fresh" >&2 || return 1
    trap - EXIT
)

# Require the original slot to remain confirmed, healthy and distinct.
be10000_sysupgrade_original_safe_locked() (
    local active_mtd target_mtd health
    [ "$#" -eq 9 ] || return 1
    active_mtd="$8"; target_mtd="$9"
    [ "$active_mtd" != "$target_mtd" ] || return 1
    be10000_install_check_markers || return 1
    be10000_install_check_physical_layout "$active_mtd" >&2 || return 1
    be10000_install_check_physical_layout "$target_mtd" >&2 || return 1
    health="$(be10000_install_nand_health "$active_mtd")" || return 1
    be10000_install_check_nand_health "$health" "$health" >&2 || return 1
    be10000_sysupgrade_recheck_bound_env_locked "$1" "$2" "$3" "$4" "$5" "$6" "$7" || return 1
)

# Derive payload metadata directly from the private validated image.
be10000_sysupgrade_alternate_locked() (
    local restore_record
    local work mh token active target slot0 slot1 flags ih bh eh vh
    local active_mtd target_mtd archive ah kl rl kh rh size marker record
    [ "$#" -eq 3 ] || return 1
    work="$1"; mh="$2"; token="$3"
    [ "${UPGRADE_OPT_USE_CURR_PART-0}" = 0 ] || return 1
    be10000_sysupgrade_ramfs_accept_locked "$work" "$mh" "$token" >&2 || return 1
    [ "$(be10000_sysupgrade_read_field "$work" context MODE)" = alternate ] || return 1
    active="$(be10000_sysupgrade_read_field "$work" context ACTIVE)" || return 1
    target="$(be10000_sysupgrade_read_field "$work" context TARGET)" || return 1
    slot0="$(be10000_sysupgrade_read_field "$work" identity SLOT0_MTD)" || return 1
    slot1="$(be10000_sysupgrade_read_field "$work" identity SLOT1_MTD)" || return 1
    flags="$(be10000_sysupgrade_read_field "$work" identity BOOT_FLAGS)" || return 1
    ih="$(be10000_sysupgrade_read_field "$work" context IMAGE_SHA256)" || return 1
    bh="$(be10000_sysupgrade_read_field "$work" context BACKUP_SHA256)" || return 1
    eh="$(be10000_sysupgrade_read_field "$work" context ENV_SHA256)" || return 1
    vh="$(be10000_sysupgrade_read_field "$work" context VERIFIER_SHA256)" || return 1
    case "$active:$target" in
        0:1) active_mtd="$slot0"; target_mtd="$slot1" ;;
        1:0) active_mtd="$slot1"; target_mtd="$slot0" ;;
        *) return 1 ;;
    esac
    archive=; ah=
    if [ "$bh" != NONE ]; then archive="$work/sysupgrade.tgz"; ah="$bh"; fi

    # Prepare the actual restore archive before ENV or NAND changes.
    # The original archive remains bound to BACKUP_SHA256.
    if [ "$bh" != NONE ]; then
        if ! restore_record="$(be10000_sysupgrade_prepare_restore_archive \
            "$work" "$bh")"; then

            be10000_install_check_write_marker_clear || return 1
            be10000_sysupgrade_original_safe_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" "$active_mtd" "$target_mtd" || return 1
            be10000_sysupgrade_clear_reservation_locked alternate "$active" "$target" "$ih" "$token" >&2 || return 1
            be10000_sysupgrade_emit_result_locked alternate prewrite-verified "$mh" "$token"
            return $?
        fi

        archive="$(printf '%s\n' "$restore_record" | sed -n '1p')" ||
            return 1

        ah="$(printf '%s\n' "$restore_record" | sed -n '2p')" ||
            return 1

        [ "$(printf '%s\n' "$restore_record" | wc -l)" = 2 ] ||
            return 1

        case "$archive" in
            "$work/sysupgrade.tgz"|"$work/restore.tgz") ;;
            *) return 1 ;;
        esac

        printf '%s\n' "$ah" |
            grep -qE '^[0-9a-f]{64}$' || return 1

        [ -f "$archive" ] && [ ! -L "$archive" ] ||
            return 1

        [ "$(be10000_install_sha256 "$archive")" = "$ah" ] ||
            return 1
    fi

    # No destructive operation before this gate. A preparation failure may
    # authorize original boot only after a fresh physical proof.
    if ! be10000_sysupgrade_prepare_payloads "$work/sysupgrade.img" "$work" "$ih" >&2; then
        be10000_install_check_write_marker_clear || return 1
        be10000_sysupgrade_original_safe_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" "$active_mtd" "$target_mtd" || return 1
        be10000_sysupgrade_clear_reservation_locked alternate "$active" "$target" "$ih" "$token" >&2 || return 1
        be10000_sysupgrade_emit_result_locked alternate prewrite-verified "$mh" "$token"
        return $?
    fi
    size="$(stat -c '%s' "$work/payloads/kernel")" || return 1
    kl=$(((size + 126975) / 126976))
    size="$(stat -c '%s' "$work/payloads/root")" || return 1
    rl=$(((size + 126975) / 126976))
    kh="$(be10000_install_sha256 "$work/payloads/kernel")" || return 1
    rh="$(be10000_install_sha256 "$work/payloads/root")" || return 1
    be10000_sysupgrade_check_inputs "$work" "$kl" "$rl" "$kh" "$rh" "$archive" "$ah" >&2 || return 1
    be10000_sysupgrade_accept_context_locked "$work" "$mh" "$token" >&2 || return 1
    be10000_install_check_ubi "$active_mtd" "$target_mtd" >&2 || return 1
    be10000_install_check_target_unused "$target_mtd" >&2 || return 1
    be10000_install_check_write_marker_clear || return 1
    be10000_sysupgrade_original_safe_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" "$active_mtd" "$target_mtd" || return 1
    if ! be10000_sysupgrade_nand_locked "$active_mtd" "$target_mtd" "$work" "$ih" "$kl" "$rl" "$kh" "$rh" "$archive" "$ah" >&2; then
        # Never clear a failed-write marker. Permit original boot only when
        # the failed target is already detached and unused; otherwise HOLD.
        be10000_sysupgrade_check_detached_target_locked "$target_mtd" >&2 || return 1
        be10000_install_check_target_unused "$target_mtd" >&2 || return 1
        be10000_sysupgrade_verify_reservation_locked alternate "$active" "$target" "$ih" "$token" >&2 || return 1
        be10000_sysupgrade_original_safe_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" "$active_mtd" "$target_mtd" || return 1
        be10000_sysupgrade_emit_result_locked alternate nand-failed-env-verified "$mh" "$token"
        return $?
    fi
    be10000_sysupgrade_recheck_bound_env_locked "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" || return 1
    be10000_sysupgrade_verify_reservation_locked alternate "$active" "$target" "$ih" "$token" >&2 || return 1
    be10000_sysupgrade_env_cas_locked "$active" "$target" "$flags" >&2 || return 1
    be10000_sysupgrade_verify_activation_locked "$active" "$target" "$work" "$vh" "$eh" >&2 || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    marker=/tmp/be10000-ab-storage-uncertain
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = 'activation in progress' ] || return 1
    be10000_install_clear_write_marker "$target_mtd" "$ih" >&2 || return 1
    rm -f "$marker" || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1
    be10000_sysupgrade_clear_reservation_locked alternate "$active" "$target" "$ih" "$token" >&2 || return 1
    be10000_sysupgrade_emit_result_locked alternate activation-verified "$mh" "$token"
)

# J7-C: select fallback using the already bound ENV snapshot.
# Caller must prove fallback bootability and RAMFS isolation.
be10000_sysupgrade_select_bound_fallback_locked() (
    local active fallback slot0 slot1 flags work vh eh marker

    [ "$#" -eq 8 ] || return 1
    active="$1"; fallback="$2"
    slot0="$3"; slot1="$4"; flags="$5"
    work="$6"; vh="$7"; eh="$8"

    marker=/tmp/be10000-ab-storage-uncertain

    be10000_sysupgrade_fallback_expected \
        "$active" "$fallback" "$flags" >/dev/null || return 1

    be10000_install_check_inherited_lock || return 1
    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1

    [ ! -e "$work/env-after.bin" ] &&
        [ ! -L "$work/env-after.bin" ] || return 1

    be10000_sysupgrade_recheck_released_env_locked \
        "$active" "$slot0" "$slot1" "$flags" \
        "$work" "$vh" "$eh" || return 1

    be10000_sysupgrade_fallback_cas_locked \
        "$active" "$fallback" "$flags" || return 1

    be10000_sysupgrade_verify_fallback_locked \
        "$active" "$fallback" "$work" "$vh" "$eh" || return 1

    be10000_sysupgrade_check_fallback_identity_locked \
        "$active" "$fallback" "$slot0" "$slot1" || return 1

    be10000_install_check_inherited_lock || return 1

    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = "fallback selection in progress" ] || return 1

    rm "$marker" || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1

    echo "SYSUPGRADE_BOUND_FALLBACK=PASS"
)

# J7-C: release only the original internal boot MTD.
# Never force removal, detach other UBI devices or touch USB storage.
be10000_sysupgrade_release_current_locked() (
    local running slot0 slot1 target fallback ubi path block rc

    [ "$#" -eq 3 ] || return 1
    running="$1"; slot0="$2"; slot1="$3"

    [ "${BE10000_MANAGED_UPGRADE:-0}" = 1 ] || return 1
    [ "${UPGRADE_OPT_USE_CURR_PART:-0}" = 1 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    be10000_install_check_inherited_lock || return 1
    be10000_sysupgrade_ramfs_mounts || return 1

    [ "$(be10000_install_check_slot_mtd 0)" = "$slot0" ] || return 1
    [ "$(be10000_install_check_slot_mtd 1)" = "$slot1" ] || return 1
    [ "$slot0" != "$slot1" ] || return 1

    [ "$(be10000_install_slot_from_cmdline "$(cat /proc/cmdline)")" = "$running" ] || return 1

    case "$running" in
        0) target="$slot0"; fallback="$slot1" ;;
        1) target="$slot1"; fallback="$slot0" ;;
        *) return 1 ;;
    esac

    be10000_sysupgrade_check_detached_target_locked "$fallback" || return 1

    ubi="$(be10000_install_ubi_for_mtd "$target")" || return 1

    case "$ubi" in
        ubi0) ;;
        *) return 1 ;;
    esac

    path="/sys/class/ubi/$ubi"
    [ "$(cat "$path/mtd_num")" = "${target#mtd}" ] || return 1

    [ "$(cat "$path/${ubi}_0/name")" = kernel ] || return 1
    [ "$(cat "$path/${ubi}_1/name")" = rootfs ] || return 1

    block="/sys/class/block/ubiblock0_1"

    if [ -e "$block" ]; then
        be10000_check_device_node \
            /dev/ubi0_1 char "$path/${ubi}_1/dev" || return 1

        ubiblock --remove /dev/ubi0_1 || return 1
    fi

    [ ! -e "$block" ] || return 1

    be10000_install_check_inherited_lock || return 1
    [ "$(cat "$path/mtd_num")" = "${target#mtd}" ] || return 1

    ubidetach -m "${target#mtd}" || return 1

    be10000_sysupgrade_check_detached_target_locked "$target" || return 1
    be10000_install_check_target_unused "$target" || return 1
    be10000_install_check_inherited_lock || return 1

    echo "CURRENT_MTD_RELEASE=PASS"
)

# Read-only validation of the inactive fallback MTD.
# Structural validation is not authorization to erase the running slot.
be10000_sysupgrade_check_fallback_image_locked() (
    local running fallback slot0 slot1 work mtd image result health

    [ "$#" -eq 5 ] || return 1
    running="$1"; fallback="$2"
    slot0="$3"; slot1="$4"; work="$5"

    case "$running:$fallback" in
        0:1) mtd="$slot1" ;;
        1:0) mtd="$slot0" ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock || return 1
    be10000_sysupgrade_ramfs_mounts || return 1
    be10000_install_check_physical_layout "$mtd" || return 1
    be10000_sysupgrade_check_detached_target_locked "$mtd" || return 1
    be10000_install_check_target_unused "$mtd" || return 1

    health="$(be10000_install_nand_health "$mtd")" || return 1
    be10000_install_check_nand_health "$health" "$health" || return 1

    image="$work/fallback-readback.bin"

    [ ! -e "$image" ] && [ ! -L "$image" ] || return 1

    umask 077

    nanddump --omitoob --bb=padbad \
        -f "$image" "/dev/$mtd" || return 1

    [ -f "$image" ] && [ ! -L "$image" ] || return 1
    [ "$(stat -c '%s' "$image")" = 62914560 ] || return 1

    chmod 400 "$image" || return 1

    result="$(/usr/sbin/be10000-ubi-verify check-fallback "$image")" ||
        return 1

    printf '%s\n' "$result" >&2

    printf '%s\n' "$result" |
        grep -Fxq 'FALLBACK_STRUCTURE=PASS' || return 1

    be10000_sysupgrade_check_detached_target_locked "$mtd" || return 1
    be10000_install_check_target_unused "$mtd" || return 1
    be10000_install_check_inherited_lock || return 1

    echo "FALLBACK_READBACK_SHA256=$(be10000_install_sha256 "$image")"
    echo "FALLBACK_MTD=$mtd"
    echo "FALLBACK_ADMISSION=STRUCTURAL_ONLY"
)

# Current-slot physical admission after verified fallback selection.
be10000_sysupgrade_current_admission_locked() (
    local running fallback slot0 slot1 work vh eh fh
    local target protected actual

    [ "$#" -eq 8 ] || return 1

    running="$1"; fallback="$2"
    slot0="$3"; slot1="$4"
    work="$5"; vh="$6"; eh="$7"; fh="$8"

    [ "${BE10000_MANAGED_UPGRADE:-0}" = 1 ] || return 1
    [ "${UPGRADE_OPT_USE_CURR_PART:-0}" = 1 ] || return 1

    case "$running:$fallback" in
        0:1) target="$slot0"; protected="$slot1" ;;
        1:0) target="$slot1"; protected="$slot0" ;;
        *) return 1 ;;
    esac

    be10000_install_check_inherited_lock || return 1
    be10000_sysupgrade_ramfs_mounts || return 1
    be10000_install_check_physical_layout "$target" || return 1

    be10000_sysupgrade_check_detached_target_locked "$target" || return 1
    be10000_sysupgrade_check_detached_target_locked "$protected" || return 1

    be10000_install_check_target_unused "$target" || return 1
    be10000_install_check_target_unused "$protected" || return 1

    actual="$(be10000_install_sha256 "$work/fallback-readback.bin")" || return 1
    [ "$actual" = "$fh" ] || return 1

    be10000_sysupgrade_recheck_fallback_env_locked \
        "$running" "$fallback" "$slot0" "$slot1" \
        "$work" "$vh" "$eh" || return 1

    be10000_install_check_inherited_lock || return 1

    echo "CURRENT_TARGET=$target"
    echo "CURRENT_PROTECTED=$protected"
    echo "CURRENT_PHYSICAL_ADMISSION=PASS"
)

# Verify physical fallback independently of the failed target.
be10000_sysupgrade_recheck_fallback_media_locked() (
    local protected expected actual before after
    [ "$#" -eq 2 ] || return 1
    protected="$1"; expected="$2"

    case "$expected" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#expected}" -eq 64 ] || return 1

    be10000_install_check_inherited_lock || return 1
    be10000_install_check_physical_layout "$protected" || return 1
    be10000_sysupgrade_check_detached_target_locked "$protected" || return 1
    be10000_install_check_target_unused "$protected" || return 1

    before="$(be10000_install_nand_health "$protected")" || return 1
    be10000_install_check_nand_health "$before" "$before" || return 1

    set -o pipefail || return 1

    actual="$(nanddump --omitoob --bb=padbad \
        "/dev/$protected" | sha256sum)" || return 1

    actual="${actual%% *}"
    [ "$actual" = "$expected" ] || return 1

    after="$(be10000_install_nand_health "$protected")" || return 1
    be10000_install_check_nand_health "$before" "$after" || return 1
    be10000_sysupgrade_check_detached_target_locked "$protected" || return 1
    be10000_install_check_target_unused "$protected" || return 1
    be10000_install_check_inherited_lock || return 1

    echo "FALLBACK_PHYSICAL_RECHECK=PASS"
)

# Fallback ENV verification independent of target attachment.
be10000_sysupgrade_verify_fallback_persistent_locked() (
    local running fallback slot0 slot1 work vh eh fresh result

    [ "$#" -eq 7 ] || return 1
    running="$1"; fallback="$2"
    slot0="$3"; slot1="$4"
    work="$5"; vh="$6"; eh="$7"

    be10000_install_check_inherited_lock || return 1
    be10000_install_check_markers || return 1

    be10000_sysupgrade_check_fallback_identity_locked \
        "$running" "$fallback" "$slot0" "$slot1" || return 1

    be10000_install_check_env_verifier "$work" "$vh" || return 1

    [ "$(be10000_install_sha256 "$work/env-after.bin")" = "$eh" ] || return 1

    umask 077
    fresh="$(mktemp -d /tmp/be10000-install.XXXXXXXX)" || return 1
    trap 'be10000_install_cleanup_workspace "$fresh" >&2' EXIT

    be10000_install_env_snapshot_locked \
        openwrt "$fresh" env-before.bin || return 1

    [ "$(be10000_install_sha256 "$fresh/env-before.bin")" = "$eh" ] || return 1

    cmp -s "$work/env-after.bin" "$fresh/env-before.bin" || return 1

    result="$("$work/be10000-env-verify" check \
        "$fresh/env-before.bin" "$fallback $fallback 1 0 0 0")" || return 1

    printf '%s\n' "$result" | grep -Fxq ENV_CHECK=PASS || return 1
    printf '%s\n' "$result" | grep -Fxq PERSISTENT_ENV_FLAGS=PASS || return 1

    be10000_sysupgrade_check_fallback_identity_locked \
        "$running" "$fallback" "$slot0" "$slot1" || return 1

    be10000_install_check_inherited_lock || return 1
    be10000_install_cleanup_workspace "$fresh" || return 1
    trap - EXIT

    echo "FALLBACK_PERSISTENT_ENV=PASS"
)

# Current-slot qualification gate.
# RAMFS release qualified by DEV-K09-R4; runtime admission remains mandatory.
be10000_sysupgrade_current_qualified_locked() {
    # RAMFS current-slot release qualified by DEV-K09-R4.
    # All runtime identity, lock, fallback, ENV and NAND
    # admission checks remain mandatory.
    be10000_install_check_inherited_lock >&2 || return 1
    return 0
}

be10000_sysupgrade_current_locked() (
    local restore_record
    local work mh token active target fallback slot0 slot1
    local flags ih bh eh vh fh feh active_mtd fallback_mtd
    local archive ah kl rl kh rh size result fresh marker

    [ "$#" -eq 3 ] || return 1
    work="$1"; mh="$2"; token="$3"

    [ "${UPGRADE_OPT_USE_CURR_PART:-0}" = 1 ] || return 1

    be10000_sysupgrade_ramfs_accept_locked \
        "$work" "$mh" "$token" >&2 || return 1

    [ "$(be10000_sysupgrade_read_field "$work" context MODE)" = current ] || return 1

    active="$(be10000_sysupgrade_read_field "$work" context ACTIVE)" || return 1
    target="$(be10000_sysupgrade_read_field "$work" context TARGET)" || return 1

    [ "$active" = "$target" ] || return 1

    slot0="$(be10000_sysupgrade_read_field "$work" identity SLOT0_MTD)" || return 1
    slot1="$(be10000_sysupgrade_read_field "$work" identity SLOT1_MTD)" || return 1
    flags="$(be10000_sysupgrade_read_field "$work" identity BOOT_FLAGS)" || return 1

    ih="$(be10000_sysupgrade_read_field "$work" context IMAGE_SHA256)" || return 1
    bh="$(be10000_sysupgrade_read_field "$work" context BACKUP_SHA256)" || return 1
    eh="$(be10000_sysupgrade_read_field "$work" context ENV_SHA256)" || return 1
    vh="$(be10000_sysupgrade_read_field "$work" context VERIFIER_SHA256)" || return 1

    case "$active" in
        0) fallback=1; active_mtd="$slot0"; fallback_mtd="$slot1" ;;
        1) fallback=0; active_mtd="$slot1"; fallback_mtd="$slot0" ;;
        *) return 1 ;;
    esac

    archive=; ah=
    if [ "$bh" != NONE ]; then
        archive="$work/sysupgrade.tgz"
        ah="$bh"
    fi


    # Prepare the actual restore archive before ENV or NAND changes.
    # The original archive remains bound to BACKUP_SHA256.
    if [ "$bh" != NONE ]; then
        if ! restore_record="$(be10000_sysupgrade_prepare_restore_archive \
            "$work" "$bh")"; then

            be10000_sysupgrade_current_prewrite_recovery_locked \
                "$work" "$mh" "$token"

            return $?
        fi

        archive="$(printf '%s\n' "$restore_record" | sed -n '1p')" ||
            return 1

        ah="$(printf '%s\n' "$restore_record" | sed -n '2p')" ||
            return 1

        [ "$(printf '%s\n' "$restore_record" | wc -l)" = 2 ] ||
            return 1

        case "$archive" in
            "$work/sysupgrade.tgz"|"$work/restore.tgz") ;;
            *) return 1 ;;
        esac

        printf '%s\n' "$ah" |
            grep -qE '^[0-9a-f]{64}$' || return 1

        [ -f "$archive" ] && [ ! -L "$archive" ] ||
            return 1

        [ "$(be10000_install_sha256 "$archive")" = "$ah" ] ||
            return 1
    fi

    # Prepare and verify all payloads before changing ENV.
    if ! be10000_sysupgrade_prepare_payloads \
        "$work/sysupgrade.img" "$work" "$ih" >&2; then

        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"

        return $?
    fi

    size="$(stat -c '%s' "$work/payloads/kernel")" || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }
    kl=$(((size + 126975) / 126976))

    size="$(stat -c '%s' "$work/payloads/root")" || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }
    rl=$(((size + 126975) / 126976))

    kh="$(be10000_install_sha256 "$work/payloads/kernel")" || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }
    rh="$(be10000_install_sha256 "$work/payloads/root")" || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }

    be10000_sysupgrade_check_inputs \
        "$work" "$kl" "$rl" "$kh" "$rh" "$archive" "$ah" >&2 || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }

    be10000_sysupgrade_accept_context_locked \
        "$work" "$mh" "$token" >&2 || return 1

    result="$(be10000_sysupgrade_check_fallback_image_locked \
        "$active" "$fallback" "$slot0" "$slot1" "$work")" || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }

    printf '%s\n' "$result" >&2

    fh="$(be10000_install_sha256 "$work/fallback-readback.bin")" || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }

    be10000_sysupgrade_recheck_fallback_media_locked \
        "$fallback_mtd" "$fh" >&2 || {
        be10000_sysupgrade_current_prewrite_recovery_locked \
            "$work" "$mh" "$token"
        return $?
    }

    # Mandatory hardware gate before release or persistent changes.
    be10000_sysupgrade_current_qualified_locked || return 1

    be10000_sysupgrade_release_current_locked \
        "$active" "$slot0" "$slot1" >&2 || return 1

    be10000_sysupgrade_recheck_released_env_locked \
        "$active" "$slot0" "$slot1" "$flags" "$work" "$vh" "$eh" >&2 || return 1

    be10000_sysupgrade_select_bound_fallback_locked \
        "$active" "$fallback" "$slot0" "$slot1" \
        "$flags" "$work" "$vh" "$eh" >&2 || return 1

    feh="$(be10000_install_sha256 "$work/env-after.bin")" || return 1

    be10000_sysupgrade_current_admission_locked \
        "$active" "$fallback" "$slot0" "$slot1" \
        "$work" "$vh" "$feh" "$fh" >&2 || return 1

    be10000_sysupgrade_recheck_fallback_media_locked \
        "$fallback_mtd" "$fh" >&2 || return 1

    if ! be10000_sysupgrade_nand_locked \
        "$fallback_mtd" "$active_mtd" "$work" "$ih" \
        "$kl" "$rl" "$kh" "$rh" "$archive" "$ah" current >&2
    then
        be10000_sysupgrade_check_detached_target_locked \
            "$active_mtd" >&2 || return 1

        be10000_install_check_target_unused \
            "$active_mtd" >&2 || return 1

        be10000_sysupgrade_verify_fallback_persistent_locked \
            "$active" "$fallback" "$slot0" "$slot1" \
            "$work" "$vh" "$feh" >&2 || return 1

        be10000_sysupgrade_recheck_fallback_media_locked \
            "$fallback_mtd" "$fh" >&2 || return 1

        be10000_sysupgrade_verify_reservation_locked \
            current "$active" "$target" "$ih" "$token" >&2 || return 1

        be10000_sysupgrade_emit_result_locked \
            current nand-failed-fallback-verified "$mh" "$token"

        return $?
    fi

    be10000_sysupgrade_verify_fallback_persistent_locked \
        "$active" "$fallback" "$slot0" "$slot1" \
        "$work" "$vh" "$feh" >&2 || return 1

    be10000_sysupgrade_recheck_fallback_media_locked \
        "$fallback_mtd" "$fh" >&2 || return 1

    umask 077
    fresh="$(mktemp -d /tmp/be10000-install.XXXXXXXX)" || return 1

    cp "$work/be10000-env-verify" "$fresh/be10000-env-verify" || return 1
    chmod 500 "$fresh/be10000-env-verify" || return 1

    be10000_sysupgrade_reactivate_current_locked \
        "$active" "$fallback" "$slot0" "$slot1" \
        "$work" "$fresh" "$vh" "$feh" "$ih" >&2 || return 1

    marker=/tmp/be10000-ab-storage-uncertain

    be10000_install_check_inherited_lock || return 1
    [ -f "$marker" ] && [ ! -L "$marker" ] || return 1
    [ "$(stat -c '%u:%a' "$marker")" = 0:600 ] || return 1
    [ "$(cat "$marker")" = 'activation in progress' ] || return 1

    be10000_install_clear_write_marker "$active_mtd" "$ih" >&2 || return 1

    rm -f "$marker" || return 1
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1

    be10000_sysupgrade_clear_reservation_locked \
        current "$active" "$target" "$ih" "$token" >&2 || return 1

    be10000_sysupgrade_emit_result_locked \
        current activation-verified "$mh" "$token"
)

# Current-slot identity after release of both boot MTDs.
be10000_sysupgrade_released_identity_locked() (
    local active slot0 slot1 flags actual env target

    [ "$#" -eq 4 ] || return 1
    active="$1"; slot0="$2"; slot1="$3"; flags="$4"

    [ "${BE10000_MANAGED_UPGRADE:-0}" = 1 ] || return 1
    [ "${UPGRADE_OPT_USE_CURR_PART:-0}" = 1 ] || return 1
    [ "$(id -u)" = 0 ] || return 1

    case "$active" in
        0) target="$slot0" ;;
        1) target="$slot1" ;;
        *) return 1 ;;
    esac

    [ "$flags" = "$active $active 1 0 0 0" ] || return 1

    be10000_install_check_inherited_lock || return 1
    be10000_sysupgrade_ramfs_mounts || return 1

    [ "$(be10000_install_detect_system)" = openwrt ] || return 1

    actual="$(be10000_install_slot_from_cmdline "$(cat /proc/cmdline)")" || return 1
    [ "$actual" = "$active" ] || return 1

    [ "$(be10000_install_check_slot_mtd 0)" = "$slot0" ] || return 1
    [ "$(be10000_install_check_slot_mtd 1)" = "$slot1" ] || return 1
    [ "$slot0" != "$slot1" ] || return 1

    env="$(be10000_install_check_env_mtd)" || return 1
    [ "$env" != "$slot0" ] && [ "$env" != "$slot1" ] || return 1

    for target in "$slot0" "$slot1"; do
        be10000_install_check_physical_layout "$target" || return 1
        be10000_sysupgrade_check_detached_target_locked "$target" || return 1
        be10000_install_check_target_unused "$target" || return 1
    done

    actual="$(be10000_install_read_flags openwrt)" || return 1
    [ "$actual" = "$flags" ] || return 1

    be10000_install_check_inherited_lock || return 1

    echo "CURRENT_RELEASED_IDENTITY=PASS"
)

# Last gate before a destructive current-slot NAND operation.
be10000_sysupgrade_current_nand_gate_locked() (
    local protected target slot0 slot1 running fallback

    [ "$#" -eq 2 ] || return 1
    protected="$1"; target="$2"

    be10000_sysupgrade_current_qualified_locked || return 1
    be10000_install_check_inherited_lock || return 1
    be10000_sysupgrade_ramfs_mounts || return 1
    be10000_install_check_markers || return 1

    slot0="$(be10000_install_check_slot_mtd 0)" || return 1
    slot1="$(be10000_install_check_slot_mtd 1)" || return 1

    [ "$slot0" != "$slot1" ] || return 1

    case "$target:$protected" in
        "$slot0:$slot1") running=0; fallback=1 ;;
        "$slot1:$slot0") running=1; fallback=0 ;;
        *) return 1 ;;
    esac

    be10000_sysupgrade_check_fallback_identity_locked \
        "$running" "$fallback" "$slot0" "$slot1" || return 1

    be10000_install_check_physical_layout "$target" || return 1
    be10000_install_check_physical_layout "$protected" || return 1

    be10000_sysupgrade_check_detached_target_locked "$target" || return 1
    be10000_sysupgrade_check_detached_target_locked "$protected" || return 1

    be10000_install_check_target_unused "$target" || return 1
    be10000_install_check_target_unused "$protected" || return 1

    be10000_install_check_inherited_lock || return 1
)

be10000_sysupgrade_recheck_released_env_locked() (
    local active slot0 slot1 flags work vh eh fresh result
    [ "$#" -eq 7 ] || return 1
    active="$1"; slot0="$2"; slot1="$3"; flags="$4"
    work="$5"; vh="$6"; eh="$7"
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_sysupgrade_released_identity_locked "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    be10000_install_check_env_verifier "$work" "$vh" >&2 || return 1
    [ "$(be10000_install_sha256 "$work/env-before.bin")" = "$eh" ] || return 1
    umask 077
    fresh="$(mktemp -d /tmp/be10000-install.XXXXXXXX)" || return 1
    trap 'be10000_install_cleanup_workspace "$fresh" >&2' EXIT
    be10000_install_env_snapshot_locked openwrt "$fresh" env-before.bin >&2 || return 1
    [ "$(be10000_install_sha256 "$fresh/env-before.bin")" = "$eh" ] || return 1
    cmp -s "$work/env-before.bin" "$fresh/env-before.bin" || return 1
    result="$("$work/be10000-env-verify" check "$fresh/env-before.bin" "$flags")" || return 1
    printf '%s\n' "$result" | grep -Fxq ENV_CHECK=PASS || return 1
    printf '%s\n' "$result" | grep -Fxq PERSISTENT_ENV_FLAGS=PASS || return 1
    be10000_sysupgrade_released_identity_locked "$active" "$slot0" "$slot1" "$flags" >&2 || return 1
    be10000_install_check_inherited_lock >&2 || return 1
    be10000_install_cleanup_workspace "$fresh" >&2 || return 1
    trap - EXIT
)

# Current-slot recovery before persistent transaction changes.
# Only callable from explicitly non-destructive transaction branches.
# Never authorizes reboot after an uncertain storage release.
be10000_sysupgrade_current_prewrite_recovery_locked() (
    local work mh token active target slot0 slot1
    local flags ih eh vh active_mtd fallback_mtd health

    [ "$#" -eq 3 ] || return 1

    work="$1"; mh="$2"; token="$3"

    [ "${BE10000_MANAGED_UPGRADE:-0}" = 1 ] || return 1
    [ "${UPGRADE_OPT_USE_CURR_PART:-0}" = 1 ] || return 1

    be10000_sysupgrade_ramfs_mounts >&2 || return 1
    be10000_sysupgrade_ramfs_result_fd || return 1
    be10000_install_check_inherited_lock >&2 || return 1

    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1

    # Require successful release of the old storage tree.
    awk '
        $5=="/mnt" ||
        index($5,"/mnt/")==1 ||
        $5=="/overlay" ||
        index($5,"/overlay/")==1 {bad=1}
        END {exit bad+0}
    ' /proc/self/mountinfo || return 1

    . /lib/functions/be10000-swap-release.sh || return 1

    [ "$(be10000_swap_count /proc/swaps)" = 0 ] || return 1

    be10000_sysupgrade_accept_context_locked \
        "$work" "$mh" "$token" >&2 || return 1

    [ "$(be10000_sysupgrade_read_field \
        "$work" context MODE)" = current ] || return 1

    active="$(be10000_sysupgrade_read_field \
        "$work" context ACTIVE)" || return 1

    target="$(be10000_sysupgrade_read_field \
        "$work" context TARGET)" || return 1

    [ "$active" = "$target" ] || return 1

    slot0="$(be10000_sysupgrade_read_field \
        "$work" identity SLOT0_MTD)" || return 1

    slot1="$(be10000_sysupgrade_read_field \
        "$work" identity SLOT1_MTD)" || return 1

    flags="$(be10000_sysupgrade_read_field \
        "$work" identity BOOT_FLAGS)" || return 1

    ih="$(be10000_sysupgrade_read_field \
        "$work" context IMAGE_SHA256)" || return 1

    eh="$(be10000_sysupgrade_read_field \
        "$work" context ENV_SHA256)" || return 1

    vh="$(be10000_sysupgrade_read_field \
        "$work" context VERIFIER_SHA256)" || return 1

    case "$active" in
        0) active_mtd="$slot0"; fallback_mtd="$slot1" ;;
        1) active_mtd="$slot1"; fallback_mtd="$slot0" ;;
        *) return 1 ;;
    esac

    [ "$active_mtd" != "$fallback_mtd" ] || return 1

    [ "$flags" = "$active $active 1 0 0 0" ] || return 1

    be10000_install_check_physical_layout \
        "$active_mtd" >&2 || return 1

    be10000_install_check_physical_layout \
        "$fallback_mtd" >&2 || return 1

    health="$(be10000_install_nand_health \
        "$active_mtd")" || return 1

    be10000_install_check_nand_health \
        "$health" "$health" >&2 || return 1

    # Reuse the qualified UBI release procedure.
    # A partial or uncertain release must remain HOLD.
    be10000_sysupgrade_release_current_locked \
        "$active" "$slot0" "$slot1" >&2 || return 1

    be10000_sysupgrade_recheck_released_env_locked \
        "$active" "$slot0" "$slot1" \
        "$flags" "$work" "$vh" "$eh" >&2 || return 1

    be10000_install_check_markers || return 1
    be10000_install_check_write_marker_clear || return 1
    be10000_install_check_inherited_lock >&2 || return 1

    be10000_sysupgrade_clear_reservation_locked \
        current "$active" "$target" "$ih" "$token" >&2 || return 1

    echo "CURRENT_PREWRITE_RECOVERY=PASS" >&2

    be10000_sysupgrade_emit_result_locked \
        current prewrite-verified "$mh" "$token"
)

# Derive a restore archive from the immutable, context-bound backup.
# Output consists of exactly two lines: archive path and SHA256.
# Called before ENV activation or NAND modification.
be10000_sysupgrade_prepare_restore_archive() (
    local work expected archive result status digest actual count
    local output

    [ "$#" -eq 2 ] || return 1

    work="$1"
    expected="$2"

    [ -d "$work" ] && [ ! -L "$work" ] || return 1

    printf '%s\n' "$expected" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    archive="$work/sysupgrade.tgz"

    [ -f "$archive" ] && [ ! -L "$archive" ] || return 1

    actual="$(sha256sum "$archive")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1

    . /lib/functions/be10000-extroot-fstab.sh || return 1
    . /lib/functions/be10000-extroot-archive.sh || return 1

    result="$(be10000_prepare_extroot_archive \
        "$archive" "$work" "$expected")" || return 1

    status="$(printf '%s\n' "$result" |
        awk -F= '
            $1=="ARCHIVE_TRANSFORMATION" {
                print $2
                n++
            }
            END {if(n!=1) exit 1}
        ')" || return 1

    digest="$(printf '%s\n' "$result" |
        awk -F= '
            $1=="RESTORE_SHA256" {
                print $2
                n++
            }
            END {if(n!=1) exit 1}
        ')" || return 1

    count="$(printf '%s\n' "$result" |
        awk -F= '
            $1=="EXTROOT_ENTRIES_DISABLED" {
                print $2
                n++
            }
            END {if(n!=1) exit 1}
        ')" || return 1

    case "$count" in
        ''|*[!0-9]*) return 1 ;;
    esac

    printf '%s\n' "$digest" |
        grep -qE '^[0-9a-f]{64}$' || return 1

    case "$status" in
        NOT_REQUIRED)
            [ "$count" = 0 ] || return 1
            [ "$digest" = "$expected" ] || return 1
            [ ! -e "$work/restore.tgz" ] || return 1
            [ ! -L "$work/restore.tgz" ] || return 1
            output="$archive"
            ;;
        PREPARED)
            [ "$count" -gt 0 ] || return 1
            output="$work/restore.tgz"
            [ -f "$output" ] && [ ! -L "$output" ] || return 1
            ;;
        *)
            return 1
            ;;
    esac

    actual="$(sha256sum "$archive")" || return 1
    [ "${actual%% *}" = "$expected" ] || return 1

    actual="$(sha256sum "$output")" || return 1
    [ "${actual%% *}" = "$digest" ] || return 1

    printf 'BE10000: archive transformation=%s\n' "$status" >&2
    printf 'BE10000: extroot entries disabled=%s\n' "$count" >&2
    printf 'BE10000: original backup SHA256=%s\n' "$expected" >&2
    printf 'BE10000: restore backup SHA256=%s\n' "$digest" >&2

    printf '%s\n%s\n' "$output" "$digest"
)
