# Prepare a temporary internal-root configuration after sysupgrade.
# Preserve the original fstab and leave external storage untouched.

be10000_prepare_extroot_fstab() (
    local conf saved work sections section target enabled count

    [ "$#" -eq 2 ] || return 1

    conf="$1"
    saved="$2"

    [ -d "$conf" ] && [ ! -L "$conf" ] || return 1
    [ -f "$conf/fstab" ] || return 1
    [ ! -L "$conf/fstab" ] || return 1

    umask 077

    work="$(mktemp -d "$conf/.be10000-fstab.XXXXXXXX")" ||
        return 1

    trap 'rm -rf "$work"' EXIT

    mkdir "$work/config" "$work/delta" \
        "$work/verify-delta" "$work/override" || return 1

    cp -p "$conf/fstab" "$work/config/fstab" || return 1
    cp -p "$conf/fstab" "$work/original" || return 1

    isolated_uci() {
        uci -c "$work/config" -C "$work/override" -t "$work/delta" "$@"
    }

    sections="$(isolated_uci -q show fstab)" || return 1

    sections="$(printf '%s\n' "$sections" |
        awk -F= '
            $2=="mount" {
                sub(/^fstab\./,"",$1)
                print $1
            }
        ')" || return 1

    count=0

    set -f

    for section in $sections; do

        target="$(isolated_uci -q get \
            "fstab.$section.target")" || continue

        case "$target" in
            /|/overlay) ;;
            *) continue ;;
        esac

        enabled="$(isolated_uci -q get \
            "fstab.$section.enabled")" || enabled=1

        case "$enabled" in
            0) continue ;;
            1) ;;
            *) return 1 ;;
        esac

        isolated_uci set \
            "fstab.$section.enabled=0" || return 1

        count=$((count+1))

    done

    if [ "$count" = 0 ]; then
        echo "EXTROOT_ENTRIES_DISABLED=0"
        return 0
    fi

    [ ! -e "$saved" ] && [ ! -L "$saved" ] || return 1

    # Prevent disabled Extroot from becoming an anonymous mount.
    local globals global

    globals="$(isolated_uci -q show fstab |
        awk -F= '$2=="global" {
            sub(/^fstab\./,"",$1)
            print $1
        }')" || return 1

    for global in $globals; do
        isolated_uci set             "fstab.$global.anon_mount=0" || return 1
    done

    isolated_uci commit fstab || return 1

    # Verify the committed file without the transaction delta.
    isolated_uci() {
        uci -c "$work/config" -C "$work/override" -t "$work/verify-delta" "$@"
    }

    isolated_uci -q show fstab >/dev/null || return 1

    for section in $sections; do

        target="$(isolated_uci -q get \
            "fstab.$section.target")" || continue

        case "$target" in
            /|/overlay)
                [ "$(isolated_uci -q get \
                    "fstab.$section.enabled")" = 0 ] ||
                    return 1
                ;;
        esac

    done

    if cmp -s "$work/config/fstab" "$work/original"; then
        echo "EXTROOT_FSTAB_ERROR: commit did not change file" >&2
        return 1
    fi

    cmp "$conf/fstab" "$work/original" || return 1

    # Preserve the original before replacing the active configuration.
    (
        set -C
        cat "$work/original" > "$saved"
    ) || return 1

    chmod 600 "$saved" || return 1

    cmp "$saved" "$work/original" || return 1

    sync || return 1

    cmp "$conf/fstab" "$work/original" || return 1

    mv -f "$work/config/fstab" "$conf/fstab" || return 1

    sync || return 1

    printf 'EXTROOT_ENTRIES_DISABLED=%s\n' "$count"
)
