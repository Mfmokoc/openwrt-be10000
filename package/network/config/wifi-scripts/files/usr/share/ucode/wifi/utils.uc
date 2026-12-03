'use strict';

import { readfile, realpath, lsdir } from "fs";
import * as nl80211 from "nl80211";

export function json_file_read(path) {
	let data = readfile(path);

	if (data == null)
		return null;

	try {
		return json(data);
	} catch (e) {
		return null;
	}
}

function board_wlan() {
	let board = json_file_read("/etc/board.json");

	return type(board?.wlan) == "object"
		? board.wlan : null;
}

function phy_filename(phy, name) {
	return `/sys/class/ieee80211/${phy}/${name}`;
}

function phy_file(phy, name) {
	return trim(readfile(phy_filename(phy, name)) ?? "");
}

function phy_index(phy) {
	let value = phy_file(phy, "index");

	if (!match(value, /^[0-9]+$/))
		return null;

	return +value;
}

function phy_path_match(phy, path) {
	if (!phy || !path)
		return false;

	let phy_path = realpath(phy_filename(phy, "device"));

	if (!phy_path)
		return false;

	return substr(phy_path, -length(path)) == path;
}

function __find_phy_by_path(phys, path) {
	if (!path)
		return null;

	path = split(path, "+");
	phys = filter(phys, (phy) =>
		phy_path_match(phy, path[0]) &&
		phy_index(phy) != null);
	phys = sort(phys, (a, b) => phy_index(a) - phy_index(b));

	return phys[+path[1]];
}

function find_phy_by_macaddr(phys, macaddr) {
	if (type(macaddr) != "string" || !macaddr)
		return null;

	macaddr = lc(macaddr);
	return filter(phys, (phy) => phy_file(phy, "macaddress") == macaddr)[0];
}

function rename_phy_by_name(phys, name, rename) {
	let data = board_wlan();
	if (!data)
		return;

	data = data[name];
	if (!data)
		return;

	let prev_name = __find_phy_by_path(phys, data.path);
	if (!prev_name)
		return;

	if (!rename)
		return true;

	let idx = phy_index(prev_name);

	if (idx == null)
		return null;

	nl80211.request(nl80211.const.NL80211_CMD_SET_WIPHY, 0, {
		wiphy: idx,
		wiphy_name: name
	});

	if (phy_index(name) != idx)
		return null;

	let prev_idx = index(phys, prev_name);
	if (prev_idx >= 0)
		phys[prev_idx] = name;

	return true;
}

function find_phy_by_path(phys, path) {
	let name = __find_phy_by_path(phys, path);
	if (!name)
		return;

	let data = board_wlan();
	if (!data || data[name])
		return name;

	for (let cur_name, cur_data in data) {
		if (!phy_path_match(name, cur_data.path))
			continue;

		let idx = phy_index(name);

		if (idx == null)
			return null;

		nl80211.request(nl80211.const.NL80211_CMD_SET_WIPHY, 0, {
			wiphy: idx,
			wiphy_name: cur_name
		});

		if (phy_index(cur_name) == idx)
			return cur_name;

		if (phy_index(name) == idx)
			return name;

		return null;
	}

	return name;
}

function find_phy_by_name(phys, name, rename) {
	if (type(name) != "string" || !name)
		return null;

	if (index(phys, name) >= 0)
		return name;

	if (!rename_phy_by_name(phys, name, rename))
		return;

	if (!rename)
		return name;

	return index(phys, name) < 0 ? null : name;
}

export function find_phy(config, rename) {
	if (type(config) != "object")
		return null;

	let phys = lsdir("/sys/class/ieee80211") ?? [];

	if (!length(phys))
		return null;

	return find_phy_by_path(phys, config.path) ??
	       find_phy_by_macaddr(phys, config.macaddr) ??
	       find_phy_by_name(phys, config.phy, rename);
};
