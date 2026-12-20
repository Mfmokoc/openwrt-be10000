be10000_post_restore() (
    local board

    board="$(cat /tmp/sysinfo/board_name 2>/dev/null)"

    [ "$board" = "xiaomi,be10000" ] || return 0

    awk '
        $2 == "/overlay" &&
        $3 == "ubifs" &&
        $1 ~ /^\/dev\/ubi[0-9]+_[0-9]+$/ {
            found=1
        }
        END { exit !found }
    ' /proc/mounts || return 1

    [ -e /etc/config/fstab ] || return 0

    . /lib/functions/be10000-extroot-fstab.sh || return 1

    be10000_prepare_extroot_fstab \
        /etc/config \
        /etc/be10000-fstab.pre-sysupgrade || return 1

    . /lib/functions/be10000-extroot-migrate.sh || return 1

    if ! be10000_extroot_migrate; then
        echo "BE10000: Extroot migration deferred; keeping internal overlay" >&2
    fi

    return 0
)

be10000_extroot_recovery() (
    local conf saved work

    umask 077

    awk '
        $2 == "/overlay" &&
        $3 == "ubifs" &&
        $1 ~ /^\/dev\/ubi[0-9]+_[0-9]+$/ {
            found=1
        }
        END { exit !found }
    ' /proc/mounts || return 1

    conf=/etc/config

    [ -d "$conf" ] && [ ! -L "$conf" ] || return 1

    saved="$(mktemp /etc/be10000-fstab.recovery.XXXXXXXX)" ||
        return 1

    cp "$conf/fstab" "$saved" || return 1

    cmp "$conf/fstab" "$saved" || return 1

    work="$(mktemp "$conf/.fstab.recovery.XXXXXXXX")" ||
        return 1

    cat > "$work" <<'CONFIG'
config global
    option anon_mount '0'
    option anon_swap '0'
    option auto_mount '0'
    option auto_swap '0'
    option delay_root '5'
    option check_fs '0'
CONFIG

    sync || return 1

    mv -f "$work" "$conf/fstab" || return 1

    sync || return 1

    echo "BE10000: original fstab saved at $saved" >&2
)

be10000_extroot_ram_recovery() (
    local safe

    umask 077

    [ -f /etc/config/fstab ] || return 1
    [ ! -L /etc/config/fstab ] || return 1

    safe="$(mktemp /tmp/be10000-safe-fstab.XXXXXXXX)" ||
        return 1

    cat > "$safe" <<'CONFIG'
config global
    option anon_mount '0'
    option anon_swap '0'
    option auto_mount '0'
    option auto_swap '0'
CONFIG

    mount -o bind "$safe" /etc/config/fstab ||
        return 1

    cmp "$safe" /etc/config/fstab || return 1

    echo "BE10000: temporary RAM fstab active" >&2
)
