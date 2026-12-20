#!/usr/bin/env ucode
import { readfile, stat, glob, open, unlink } from "fs";
import * as uci from 'uci';
import { maximum_channel_plan } from "wifi.channels";

const bands_order = [ "60G", "6G", "5G", "2G" ];
const htmode_order = [ "EHT", "HE", "VHT", "HT" ];

let board;
try {
	board = json(readfile("/etc/board.json") ?? "");
} catch (e) {
	exit(0);
}

if (type(board) != "object")
	exit(0);
let be10000 = trim(readfile("/tmp/sysinfo/board_name") ?? "") == "xiaomi,be10000";
if (!board.wlan)
	exit(0);

let idx = 0;
let commit;
let created_ap = {};

function trace(message) {
	if (!be10000)
		return;

	let line = `BE10000-WIFI-GEN: ${message}\n`;

	warn(line);

}

function trace_disabled(value) {
	if (value == null)
		return "missing";
	if (value == "0")
		return "0";
	if (value == "1")
		return "1";
	return "other";
}

trace("DEV-H-07-R2 generator entered");

const wireless_path = "/etc/config/wireless";
const notify_path = "/var/run/wifi-config.notify";

function pending_wireless_changes() {
	if (stat("/tmp/.uci/wireless")?.size)
		return true;

	for (let path in glob("/var/run/rpcd/uci-*/wireless") ?? []) {
		if (stat(path)?.size)
			return true;
	}

	if (length(glob("/var/run/rpcd/snapshot-files/*") ?? []))
		return true;

	if (length(glob("/var/run/rpcd/snapshot-delta/*") ?? []))
		return true;

	return false;
}

if (pending_wireless_changes())
	exit(75);
let original = readfile(wireless_path);
if (original == null)
	die("Cannot read wireless configuration");

let cfg = uci.cursor();
if (!cfg)
	die("Cannot create UCI cursor");

let config = cfg.get_all(wireless_path);
if (config == null)
	die("Cannot load wireless configuration");

function set_section(name, section_type, options) {
	if (!cfg.set("wireless", name, section_type))
		die(`Cannot create wireless.${name}`);

	for (let key, value in options) {
		if (value != null &&
		    !cfg.set("wireless", name, key, "" + value))
			die(`Cannot set wireless.${name}.${key}`);
	}
}

function radio_exists(path, macaddr, phy, radio) {
	for (let name, s in config) {
		if (s[".type"] != "wifi-device")
			continue;
		if (radio != null && int(s.radio) != radio)
			continue;
		if (s.macaddr && lc(s.macaddr) == lc(macaddr))
			return true;
		if (s.phy == phy)
			return true;
		if (!s.path || !path)
			continue;
		if (substr(s.path, -length(path)) == path)
			return true;
	}
}

for (let phy_name, phy in board.wlan) {
	let info = phy.info;
	if (!info || !length(info.bands))
		continue;

	let radios = length(info.radios) > 0 ? info.radios : [{ bands: info.bands }];
	for (let radio in radios) {
		while (config[`radio${idx}`] || config[`default_radio${idx}`])
			idx++;
		let name = "radio" + idx;

		let iface = "default_" + name;

		let band_name = filter(bands_order, (b) => radio.bands[b])[0];
		if (!band_name)
			continue;

		let band = info.bands[band_name];
		let rband = radio.bands[band_name];
		let channel = rband.default_channel ?? "auto";

		let width = band.max_width;
		if (band_name == "2G")
			width = 20;
		else if (width > 80)
			width = 80;

		let htmode = filter(htmode_order, (m) => band[lc(m)])[0];
		let prefer_he20 = be10000 && band_name == "2G" && band.he;
		if (prefer_he20)
			htmode = "HE";
		if (htmode)
			htmode += width;
		else
			htmode = "NOHT";

		if (be10000 && band_name in [ "2G", "5G" ]) {
			let modes = filter(band.modes ?? [], (mode) => {
				let m = match(mode, /^(EHT|HE|VHT|HT)(20|40|80)$/);
				return m && int(m[2]) <= width &&
				       !(prefer_he20 && m[1] == "EHT");
			});

			let plan = maximum_channel_plan(
				modes,
				rband.ap_channel_blocks ?? {},
				{ acs_exclude_dfs: true },
				true
			);

			if (plan) {
				channel = plan.channels[0];
				htmode = plan.htmode;
			} else {
				channel = "auto";
				htmode = replace(htmode, /[0-9]+$/, "20");
			}
		}

		if (!phy.path)
			continue;

		let macaddr = trim(readfile(`/sys/class/ieee80211/${phy_name}/macaddress`) ?? "");
		if (!macaddr)
			continue;
		if (radio_exists(phy.path, macaddr, phy_name, radio.index))
			continue;

		let id = match(phy_name, /^phy[0-9]/)
			? { path: phy.path }
			: { phy: phy_name };

		band_name = lc(band_name);

		let country, encryption, defaults, num_global_macaddr;
		if (band_name == '6g') {
			country = '00';
			encryption = 'owe';
		} else {
			encryption = 'none';
		}
		if (board.wlan.defaults) {
			defaults = board.wlan.defaults.ssids?.[band_name]?.ssid ? board.wlan.defaults.ssids?.[band_name] : board.wlan.defaults.ssids?.all;
			country = board.wlan.defaults.country;
			if (!country && band_name != '2g')
				defaults = null;
			num_global_macaddr = board.wlan.defaults.ssids?.[band_name]?.mac_count;
		}

		set_section(name, "wifi-device", {
			type: "mac80211",
			disabled: be10000 ? "1" : null,
			...id,
			radio: length(info.radios) > 0 ? radio.index : null,
			band: band_name,
			channel,
			htmode,
			country: country || "",
			num_global_macaddr: num_global_macaddr || ""
		});

		let ap_disabled = be10000 ? 1 : (defaults ? 0 : 1);

		trace(`create ${iface}: radio=${name} disabled=${ap_disabled}`);

		set_section(iface, "wifi-iface", {
			device: name,
			network: "lan",
			mode: "ap",
			ssid: defaults?.ssid || "OpenWrt",
			encryption: defaults?.encryption || encryption,
			key: defaults?.key || "",
			disabled: ap_disabled
		});

		if (be10000) {
			let actual = cfg.get("wireless", iface, "disabled");

			trace(`cursor ${iface}: disabled=${trace_disabled(actual)}`);

			if (actual != "1")
				die(`Unsafe generated AP configuration: ${iface}`);

			created_ap[iface] = true;
		}

		config[name] = {};
		commit = true;
	}
}

if (commit) {
	if (pending_wireless_changes())
		exit(75);

	if (readfile(wireless_path) != original)
		exit(75);

	let previously_pending = stat(notify_path);

	if (!previously_pending && !open(notify_path, "a")?.close())
		die("Cannot record pending wireless notification");

	if (!cfg.commit("wireless")) {
		if (!previously_pending)
			unlink(notify_path);
		die("Cannot commit newly discovered radios");
	}

	if (be10000) {
		let verify = uci.cursor();

		if (!verify)
			die("Cannot create verification UCI cursor");

		if (verify.get_all(wireless_path) == null)
			die("Cannot reload committed wireless configuration");

		for (let iface in created_ap) {
			let actual = verify.get("wireless", iface, "disabled");

			trace(`committed ${iface}: disabled=${trace_disabled(actual)}`);

			if (actual != "1")
				die(`Unsafe committed AP configuration: ${iface}`);
		}

		trace("new AP configuration verified");
	}
}
