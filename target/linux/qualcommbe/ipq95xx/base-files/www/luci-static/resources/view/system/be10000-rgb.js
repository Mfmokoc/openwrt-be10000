'use strict';
'require view';
'require form';

return view.extend({
	render: function() {
		var m, s, o;

		m = new form.Map('be10000_rgb',
			_('Ambient Lighting'),
			_('Configure the Xiaomi BE10000 RGB ambient lighting.'));

		s = m.section(form.NamedSection, 'settings', 'ambient');
		s.anonymous = true;
		s.addremove = false;

		o = s.option(form.Flag, 'enabled', _('Enable lighting'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.ListValue, 'mode', _('Lighting effect'));
		o.value('light', _('Static'));
		o.value('breath', _('Breathing'));
		o.value('cycle', _('Color cycle'));
		o.value('rainbow', _('Rainbow'));
		o.value('star', _('Star'));
		o.default = 'light';
		o.rmempty = false;

		o = s.option(form.Value, 'color', _('RGB color'));
		o.default = '0525FF';
		o.placeholder = '0525FF';
		o.description = _('Six hexadecimal digits without the # prefix.');
		o.rmempty = false;

		o.validate = function(section_id, value) {
			return /^[0-9a-fA-F]{6}$/.test(value)
				? true
				: _('Enter a valid six-digit RGB color.');
		};

		o.depends('mode', 'light');
		o.depends('mode', 'breath');
		o.depends('mode', 'star');
		o.retain = true;

		o = s.option(form.Value, 'brightness', _('Brightness (%)'));
		o.datatype = 'range(0,100)';
		o.default = '100';
		o.rmempty = false;

		return m.render();
	}
});
