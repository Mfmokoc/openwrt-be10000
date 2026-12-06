PART_NAME=firmware
REQUIRE_IMAGE_METADATA=1

RAMFS_COPY_BIN='fw_printenv fw_setenv head'
RAMFS_COPY_DATA='/etc/fw_env.config /var/lock/fw_printenv.lock'

if [ "$(board_name)" = "xiaomi,be10000" ]; then
        RAMFS_COPY_BIN="$RAMFS_COPY_BIN flock sha256sum stat cmp mktemp readlink"
        RAMFS_COPY_BIN="$RAMFS_COPY_BIN nanddump ubinfo ubiformat ubiattach ubidetach ubimkvol ubiupdatevol ubiblock"
        RAMFS_COPY_BIN="$RAMFS_COPY_BIN be10000-env-verify be10000-ubi-verify be10000-sealed-exec"
fi

platform_managed_upgrade() (
    local board dt
    export LC_ALL=C
    set -o pipefail || return 2
    board="$(hexdump -v -e '1/1 "%u\n"' /tmp/sysinfo/board_name | awk '
        { for(i=1;i<=NF;i++) {
            n++; c=$i+0
            if (ended || n>127) bad=1
            if (c==10) ended=1
            else if (c<33 || c>126) bad=1
            else s=s sprintf("%c",c)
        }}
        END {
            if(bad || !ended || !length(s)) exit 2
            print s
        }')" || return 2
    dt="$(hexdump -v -e '1/1 "%u\n"' /proc/device-tree/compatible | awk '
        { for(i=1;i<=NF;i++) {
            n++; c=$i+0
            if(n>=4096) bad=1
            if(c==0) {
                if(!length(s)) bad=1
                if(s=="xiaomi,be10000") found=1
                s=""
            } else if(c<33 || c>126) bad=1
            else s=s sprintf("%c",c)
        }}
        END {
            if(bad || !n || length(s)) exit 2
            print found+0
        }')" || return 2
    case "$board:$dt" in
        xiaomi,be10000:1) return 0 ;;
        xiaomi,be10000:*|*:1) return 2 ;;
        *:0) return 1 ;;
        *) return 2 ;;
    esac
)

platform_check_image() {
	local identity_rc=0
        platform_managed_upgrade || identity_rc=$?
        case "$identity_rc" in
                0|1) ;;
                *) return 74 ;;
        esac

        if [ "$identity_rc" = 0 ]; then
		/usr/sbin/be10000-ubi-verify check-sysupgrade "$1"
		case "$?" in
			0) return 0 ;;
			1) return 1 ;;
			*) return 74 ;;
		esac
	fi

	return 0;
}

platform_do_upgrade() {
	local identity_rc=0
        platform_managed_upgrade || identity_rc=$?
        case "$identity_rc" in
                0|1) ;;
                *) return 75 ;;
        esac

        if [ "$identity_rc" = 0 ]; then
		[ "${BE10000_MANAGED_UPGRADE:-0}" = 1 ] || return 75
		. /lib/functions/be10000-ab.sh || return 75
		. /lib/functions/be10000-install.sh || return 75
		. /lib/functions/be10000-sysupgrade.sh || return 75

		case "${UPGRADE_OPT_USE_CURR_PART:-0}" in
		    0)
		        be10000_sysupgrade_alternate_locked \
		            "$BE10000_CONTEXT_WORK" \
		            "$BE10000_CONTEXT_SHA256" \
		            "$BE10000_CONTEXT_TOKEN"
		        return $?
		        ;;
		    1)
		        be10000_sysupgrade_current_qualified_locked || return 75
		        be10000_sysupgrade_current_locked \
		            "$BE10000_CONTEXT_WORK" \
		            "$BE10000_CONTEXT_SHA256" \
		            "$BE10000_CONTEXT_TOKEN"
		        return $?
		        ;;
		    *)
		        return 75
		        ;;
		esac
	fi

	case "$(board_name)" in
	8devices,kiwi-dvk)
		CI_KERNPART="0:HLOS"
		CI_ROOTPART="rootfs"
		emmc_do_upgrade "$1"
		;;
	*)
		default_do_upgrade "$1"
		;;
	esac
}

platform_copy_config() {
	case "$(board_name)" in
	8devices,kiwi-dvk)
		emmc_copy_config
		;;
	esac
}
