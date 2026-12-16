// SPDX-License-Identifier: GPL-2.0-or-later
// Adapted from VIKINGYFY/immortalwrt,
// luci-app-xiaomi-control, commit 20f5b27.
'use strict';
'require view';
'require form';
'require uci';
'require fs';
'require poll';
'require dom';

function nfcOptions(section) {
	section.tab('nfc', 'NFC');
	let o = section.taboption('nfc', form.DummyValue, '_nfc_status', _('Runtime status'));
	o.renderWidget = function() { return section.map.nfcStatus; };
	o = section.taboption('nfc', form.Flag, 'nfc_enable', _('Enable NFC'),
		_('Configure NFC tag content. WPA3-only networks are not supported.'));
	o.default = '0';
	o.rmempty = false;
	function option(type, name, title, mode) {
		const value = section.taboption('nfc', type, 'nfc_' + name, title);
		value.retain = true;
		value.depends(mode ? { nfc_enable: '1', nfc_mode: mode } : { nfc_enable: '1' });
		return value;
	}
	const size = function(value) { return new TextEncoder().encode(value || '').length; };
	o = option(form.ListValue, 'mode', _('Tag content'));
	[ [ 'wifi', _('Router Wi-Fi') ], [ 'text', _('Text') ],
		[ 'uri', _('Link (URI)') ], [ 'manual', _('Manual Wi-Fi') ] ].forEach(function(entry) { o.value(entry[0], entry[1]); });
	o.default = 'wifi';
	o.rmempty = false;
	o = option(form.ListValue, 'iface', _('Access point'), 'wifi');
	uci.sections('wireless', 'wifi-iface').forEach(function(ap) {
		if (ap.mode === 'ap') o.value(ap['.name'], '%s · %s'.format(ap.ssid || ap['.name'], ap.device || ''));
	});
	o.validate = function(section_id, value) {
		const ap = uci.get('wireless', value);
		const radios = ap && (Array.isArray(ap.device) ? ap.device : (ap.device || '').split(/\s+/));
		return !!(ap && ap.mode === 'ap' && ap.disabled !== '1' && radios.length &&
			radios.every(function(id) { return uci.get('wireless', id) && uci.get('wireless', id, 'disabled') !== '1'; }) &&
			/^(none|psk(?:\+tkip)?|psk2(?:\+(?:ccmp|aes))?|(?:psk|sae)-mixed(?:\+ccmp)?)$/.test(ap.encryption || 'none')) ||
			_('Selected AP is unavailable or uses unsupported security.');
	};
	o = option(form.TextValue, 'text', _('Text'), 'text');
	o.rows = 6;
	o.description = _('Maximum 1900 UTF-8 bytes.');
	o.validate = function(section_id, value) { return (size(value) > 0 && size(value) <= 1900) || _('Text must contain 1–1900 UTF-8 bytes.'); };
	o = option(form.Value, 'uri', _('URL'), 'uri');
	o.placeholder = 'https://example.com';
	o.validate = function(section_id, value) {
		return (size(value) <= 1900 && /^[a-zA-Z][a-zA-Z0-9+.-]*:[^\s\x00-\x1f\x7f]*$/.test(value || '')) || _('Enter a valid URI (up to 1900 UTF-8 bytes).');
	};
	o = option(form.Value, 'manual_ssid', _('Network name (SSID)'), 'manual');
	o.validate = function(section_id, value) { return (size(value) > 0 && size(value) <= 32) || _('SSID must contain 1–32 UTF-8 bytes.'); };
	const security = option(form.ListValue, 'security', _('Encryption'), 'manual');
	security.value('wpa2', 'WPA2-Personal');
	security.value('none', _('No password'));
	security.default = 'wpa2';
	security.rmempty = false;
	o = section.taboption('nfc', form.Value, 'nfc_manual_key', _('Password'));
	o.password = true;
	o.retain = true;
	o.depends({ nfc_enable: '1', nfc_mode: 'manual', nfc_security: 'wpa2' });
	o.validate = function(section_id, value) {
		return ((size(value) >= 8 && size(value) <= 63) || /^[a-fA-F0-9]{64}$/.test(value || '')) || _('Password must contain 8–63 bytes or 64 hexadecimal digits.');
	};
}

return view.extend({
        load: function() {
                return Promise.all([
                        uci.load('nfc'),
                        uci.load('wireless')
                ]);
        },

        updateStatus: function() {
                return L.resolveDefault(
                        fs.read('/var/run/be10000-nfc.json'), ''
                ).then(L.bind(function(raw) {
                        let status = {};
                        try {
                                status = JSON.parse(raw) || {};
                        } catch (e) {}

                        let message = _('Status unavailable.');

                        if (status.error)
                                message = _('NFC validation or discovery failed.');
                        else if (status.available === true)
                                message = status.validated === true
                                        ? _('NFC configuration applied and verified.')
                                        : _('NFC detected. Configuration not yet applied.');
                        else if (status.available === false)
                                message = _('NFC hardware unavailable.');

                        dom.content(this.nfcStatus, message);
                }, this));
        },

        render: function() {
                const m = new form.Map(
                        'nfc',
                        _('NFC'),
                        _('Configure Xiaomi BE10000 NFC tag content.')
                );

                const s = m.section(
                        form.NamedSection, 'nfc', 'nfc'
                );

                s.addremove = false;

                this.nfcStatus = m.nfcStatus =
                        E('span', {}, _('Collecting data...'));

                nfcOptions(s);

                return m.render().then(L.bind(function(node) {
                        poll.add(
                                L.bind(this.updateStatus, this), 5
                        );
                        return this.updateStatus().then(function() {
                                return node;
                        });
                }, this));
        }
});
