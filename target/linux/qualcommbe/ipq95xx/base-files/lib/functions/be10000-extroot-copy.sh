# Derived from timofey-maykov/be7000-openwrt
# Source commit: f7e61ac6dcac69a09c18df0abb62795bd2a8e9fb

be10000_prepare_usb_overlay() {
	local src="$1" dst="$2" saved_fstab="$3" config="$2/upper/etc/config"
	# The overlayfs work directory contains transient kernel state.
	mkdir -p "$dst/work" && cp -a "$src/upper" "$dst/" || return 1
    # Do not replay the consumed sysupgrade archive.
    rm -f "$dst/upper/sysupgrade.tgz" || return 1
	[ -s "$config/network" ] && cmp -s "$src/upper/etc/config/network" "$config/network" || return 1
    [ -f "$saved_fstab" ] || return 1
    [ ! -L "$saved_fstab" ] || return 1
    [ ! -L "$config/fstab" ] || return 1
    cp -p "$saved_fstab" "$config/fstab" || return 1
    cmp -s "$saved_fstab" "$config/fstab"
}
