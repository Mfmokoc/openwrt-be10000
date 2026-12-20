# BE10000 integration of the donor overlay copy procedure.
# Run after standard sysupgrade config restoration.

be10000_extroot_migrate() (
    local saved=/etc/be10000-fstab.pre-sysupgrade
    local scratch mnt="" stage="" uuid="" dev=""
    local i=0 section fstype target enabled candidate
    local mounted=0 committed=0
    local old_upper=0 old_work=0 old_uuid=0
    local new_upper=0 new_work=0
    local need avail

    [ -s "$saved" ] && [ ! -L "$saved" ] || exit 0

    awk '$2=="/overlay" && $3=="ubifs" {ok=1}
         END {exit !ok}' /proc/mounts || exit 1

    scratch="$(mktemp -d /tmp/be10000-migrate.XXXXXX)" ||
        exit 1

    cleanup() {
        local rc=$?

        if [ "$committed" = 0 ] && [ "$mounted" = 1 ]; then
            if [ "$new_work" = 1 ]; then
                mv "$mnt/work" "$stage/new/work" || rc=1
            fi
            if [ "$new_upper" = 1 ]; then
                mv "$mnt/upper" "$stage/new/upper" || rc=1
            fi
            if [ "$old_work" = 1 ]; then
                [ ! -e "$mnt/work" ] &&
                [ ! -L "$mnt/work" ] &&
                mv "$stage/previous/work" "$mnt/work" || rc=1
            fi
            if [ "$old_upper" = 1 ]; then
                [ ! -e "$mnt/upper" ] &&
                [ ! -L "$mnt/upper" ] &&
                mv "$stage/previous/upper" "$mnt/upper" || rc=1
            fi
            if [ "$old_uuid" = 1 ]; then
                [ ! -e "$mnt/etc/.extroot-uuid" ] &&
                [ ! -L "$mnt/etc/.extroot-uuid" ] &&
                mv "$stage/previous/.extroot-uuid" \
                   "$mnt/etc/.extroot-uuid" || rc=1
            fi
            sync
        fi

        if [ "$mounted" = 1 ]; then
            umount "$mnt" || rc=1
        fi

        if [ -n "$mnt" ]; then
            rmdir "$mnt" 2>/dev/null || true
        fi

        rm -rf "$scratch"
        return "$rc"
    }

    trap cleanup EXIT

    cp "$saved" "$scratch/fstab" || exit 1
    mkdir "$scratch/uci" || exit 1

    uget() {
        uci -q -c "$scratch" -t "$scratch/uci" get "$1"
    }

    # Find the saved extroot, including anonymous UCI sections.
    while uget "fstab.@mount[$i]" >/dev/null; do
        section="fstab.@mount[$i]"
        target="$(uget "$section.target")"
        enabled="$(uget "$section.enabled")"

        if [ "$target" = /overlay ] &&
           [ "$enabled" = 1 ]; then

            [ -z "$uuid" ] || exit 1

            fstype="$(uget "$section.fstype")"
            [ -z "$fstype" ] || [ "$fstype" = ext4 ] ||
                exit 1

            uuid="$(uget "$section.uuid")"
            [ -n "$uuid" ] || exit 1
        fi

        i=$((i + 1))
    done

    [ -n "$uuid" ] || exit 0

    echo "$uuid" |
        grep -Eq '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' ||
        exit 1

    # Wait for the configured USB partition, not a hard-coded sda3.
    i=0
    while [ "$i" -lt 25 ]; do

        dev="$(block info 2>/dev/null |
            awk -v u="$uuid" '
                index($0," UUID=\"" u "\"") &&
                index($0," TYPE=\"ext4\"") {
                    sub(/:$/, "", $1)
                    d=$1
                    n++
                }
                END {if(n==1) print d}')"

        [ -n "$dev" ] && break

        sleep 1
        i=$((i + 1))
    done

    case "$dev" in
        /dev/sd[a-z][0-9]*) ;;
        *) exit 1 ;;
    esac

    [ -b "$dev" ] || exit 1

    awk -v d="$dev" '$1==d {exit 1}' /proc/mounts ||
        exit 1

    awk -v d="$dev" '$1==d {exit 1}' /proc/swaps ||
        exit 1

    mnt="$(mktemp -d /tmp/be10000-ssd.XXXXXX)" ||
        exit 1

    mount -t ext4 -o rw,noatime "$dev" "$mnt" ||
        exit 1

    mounted=1

    for candidate in "$mnt/upper" "$mnt/work"; do
        [ -d "$candidate" ] && [ ! -L "$candidate" ] ||
            exit 1
    done

    need="$(du -sk /overlay/upper | awk '{print $1}')"
    avail="$(df -k "$mnt" | awk 'NR==2 {print $4}')"

    [ "$avail" -ge "$((need + 16384))" ] || exit 1

    stage="$(mktemp -d "$mnt/.be10000-migration.XXXXXX")" ||
        exit 1

    mkdir "$stage/new" "$stage/previous" || exit 1

    . /lib/functions/be10000-extroot-copy.sh || exit 1

    # Copy the NEW internal overlay using the donor function.
    be10000_prepare_usb_overlay \
        /overlay "$stage/new" "$saved" || exit 1

    # Record managed backups without changing migration policy.
    if . /lib/functions/be10000-overlay-retention.sh; then
        be10000_record_overlay_backup "$mnt" "$stage" ||
            logger -t be10000-extroot "Backup retention deferred"
    fi

    # Mark only the newly prepared external overlay.
    sed -n "s/^DISTRIB_REVISION='\(.*\)'$/\1/p" \
        /etc/openwrt_release > \
        "$stage/new/upper/etc/be10000-extroot-migrated" || exit 1

    [ -s "$stage/new/upper/etc/be10000-extroot-migrated" ] ||
        exit 1

    rm -f "$stage/new/upper/etc/be10000-extroot-packages.done"

    # Prepare the internal fstab for the next boot.
    cat > "$scratch/next-fstab" <<EOF
config global
    option anon_mount '0'
    option anon_swap '0'
    option auto_mount '0'
    option auto_swap '0'
    option delay_root '15'
    option check_fs '0'

config mount 'extroot'
    option target '/overlay'
    option uuid '$uuid'
    option fstype 'ext4'
    option options 'rw,noatime'
    option enabled '1'
EOF

    sync || exit 1

    # Preserve the previous fstools root identity.
    if [ -e "$mnt/etc/.extroot-uuid" ] ||
       [ -L "$mnt/etc/.extroot-uuid" ]; then

        [ ! -L "$mnt/etc" ] &&
        [ -f "$mnt/etc/.extroot-uuid" ] &&
        [ ! -L "$mnt/etc/.extroot-uuid" ] || exit 1

        mv "$mnt/etc/.extroot-uuid" \
           "$stage/previous/.extroot-uuid" || exit 1

        old_uuid=1
    fi

    # Preserve the old overlay without deleting its contents.
    mv "$mnt/upper" "$stage/previous/upper" || exit 1
    old_upper=1

    mv "$mnt/work" "$stage/previous/work" || exit 1
    old_work=1

    mv "$stage/new/upper" "$mnt/upper" || exit 1
    new_upper=1

    mv "$stage/new/work" "$mnt/work" || exit 1
    new_work=1

    sync || exit 1

    # Enable extroot only after the external copy is complete.
    cp "$scratch/next-fstab" /etc/config/.fstab.extroot-new ||
        exit 1

    mv -f /etc/config/.fstab.extroot-new /etc/config/fstab ||
        exit 1

    committed=1
    sync || exit 1

    umount "$mnt" || exit 1
    mounted=0

    touch /tmp/be10000-extroot-reboot || exit 1

    echo "BE10000: Extroot migration prepared"
    echo "BE10000: Previous overlay preserved in ${stage##*/}/previous"
    echo "BE10000: New overlay will be selected on next boot"

    exit 0
)
