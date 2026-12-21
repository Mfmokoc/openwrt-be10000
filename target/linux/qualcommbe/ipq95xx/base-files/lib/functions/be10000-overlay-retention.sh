be10000_backup_id() {
    case "$1" in
        .be10000-migration.[A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9])
            return 0 ;;
        *) return 1 ;;
    esac
}

be10000_backup_dir() {
    [ -d "$1" ] && [ ! -L "$1" ]
}

be10000_managed_backup() {
    be10000_backup_dir "$1" &&
    [ -f "$1/managed-backup" ] &&
    [ ! -L "$1/managed-backup" ] &&
    [ "$(cat "$1/managed-backup")" = "${1##*/}" ]
}

be10000_record_overlay_backup() {
    local disk="$1" stage="$2"
    local id="${2##*/}" old
    local config="$2/new/upper/etc"
    local pointer="$config/be10000-overlay-backup"

    be10000_backup_id "$id" || return 1
    [ "$stage" = "$disk/$id" ] || return 1

    be10000_backup_dir "$config" || return 1

    # Discard any inherited pointer in the new staged upper.
    rm -f "$pointer" || return 1

    printf '%s\n' "$id" > "$stage/managed-backup" ||
        return 1

    if be10000_backup_dir "$disk/upper/etc" &&
       [ -f "$disk/upper/etc/be10000-overlay-backup" ] &&
       [ ! -L "$disk/upper/etc/be10000-overlay-backup" ]; then

        old="$(cat "$disk/upper/etc/be10000-overlay-backup")"

        if be10000_backup_id "$old" &&
           [ "$old" != "$id" ] &&
           be10000_managed_backup "$disk/$old"; then

            printf '%s\n' "$old" > "$stage/retire" ||
                return 1
        fi
    fi

    printf '%s\n' "$id" > "$pointer"
}

be10000_backup_unmounted() {
    awk -v p="$1" '
        $5 == p || index($5,p "/") == 1 {bad=1}
        END {exit bad}
    ' "$2"
}

be10000_cleanup_old_backup() {
    local disk="$1" current="$2" mounts="$3"
    local stage old target retired

    be10000_backup_id "$current" || return 1

    stage="$disk/$current"

    be10000_managed_backup "$stage" || return 1

    # Always retain the most recent previous overlay.
    be10000_backup_dir "$stage/previous" &&
    be10000_backup_dir "$stage/previous/upper" &&
    be10000_backup_dir "$stage/previous/work" ||
        return 1

    [ -e "$stage/retire" ] || return 0
    [ -f "$stage/retire" ] &&
    [ ! -L "$stage/retire" ] || return 1

    old="$(cat "$stage/retire")"

    be10000_backup_id "$old" || return 1
    [ "$old" != "$current" ] || return 1

    target="$disk/$old"
    retired="$disk/.be10000-retired.${old##*.}"

    # Preserve pre-existing retired directories for manual review.
    [ ! -e "$retired" ] &&
    [ ! -L "$retired" ] || return 1

    if [ -e "$target" ] || [ -L "$target" ]; then
        be10000_managed_backup "$target" || return 1

        be10000_backup_unmounted "$target" "$mounts" ||
            return 1

        mv "$target" "$retired" && sync || return 1
    fi

    if [ -e "$retired" ] || [ -L "$retired" ]; then
        be10000_backup_dir "$retired" || return 1

        be10000_backup_unmounted "$retired" "$mounts" ||
            return 1

        rm -rf -- "$retired" && sync || return 1
    fi

    rm -f "$stage/retire" || return 1
}

be10000_cleanup_overlay_backups() {
    local dev status revision current

    [ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be10000 ] ||
        return 0

    dev="$(awk '
        $2 == "/overlay" && $3 == "ext4" &&
        $4 ~ /(^|,)rw(,|$)/ {print $1}
    ' /proc/mounts)"

    case "$dev" in /dev/sd*) ;; *) return 0 ;; esac

    case "$(readlink -f "/sys/class/block/${dev##*/}")" in
        */usb[0-9]/*|*/usb[0-9][0-9]/*) ;;
        *) return 0 ;;
    esac

    awk '
        $2 == "/" && $3 == "overlay" &&
        $4 ~ /(^|,)upperdir=\/overlay\/upper(,|$)/ {ok=1}
        END {exit !ok}
    ' /proc/mounts || return 0

    [ -f /etc/be10000-extroot-packages.done ] &&
    [ ! -L /etc/be10000-extroot-packages.done ] &&
    [ -f /etc/be10000-reinstall ] &&
    [ ! -L /etc/be10000-reinstall ] &&
    [ ! -s /etc/be10000-reinstall ] ||
        return 0

    [ ! -e /sysupgrade.tgz ] &&
    [ ! -e /tmp/be10000-extroot-reboot ] &&
    [ ! -e /tmp/be10000-extroot-restore-failed ] &&
    [ ! -e /tmp/be10000-romsync.lock ] ||
        return 0

    revision="$(sed -n "s/^DISTRIB_REVISION='\(.*\)'$/\1/p" \
        /rom/etc/openwrt_release)"

    [ -n "$revision" ] &&
    [ "$(cat /etc/be10000-extroot-migrated)" = "$revision" ] ||
        return 0

    status="$(be10000-bootconfirm status)" || return 0

    echo "$status" | grep -Fxq 'boot_state=confirmed' ||
        return 0

    echo "$status" | grep -Fxq 'storage_state=no_error_marker' ||
        return 0

    [ -f /etc/be10000-overlay-backup ] &&
    [ ! -L /etc/be10000-overlay-backup ] || return 0

    current="$(cat /etc/be10000-overlay-backup)"

    be10000_cleanup_old_backup \
        /overlay "$current" /proc/self/mountinfo
}
