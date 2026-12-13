'use strict';
'require view';
'require poll';
'require meshctl.common as mc';

return view.extend({
	load: function () {
		return mc.readStatus();
	},

	render: function (data) {
		var self = this;
		var body = E('div', { id: 'meshctl-settings-body' });
		var view = E('div', { class: 'cbi-map' }, [
			mc.css(),
			E('h2', {}, [_('无线设置')]),
			E('div', { class: 'cbi-map-descr' }, [
				_('Wi-Fi 与漫游参数由主节点统一下发；本页展示 meshctl 当前实际生效的配置。'),
			]),
			E('div', { id: 'meshctl-settings-status' }),
			body,
		]);

		function paint(d) {
			var sb = document.getElementById('meshctl-settings-status');
			if (sb) sb.innerHTML = '';
			if (!d) {
				body.innerHTML = mc.emptyHint();
				return;
			}
			if (sb) sb.appendChild(mc.statusBar(d));
			body.innerHTML = self.renderBody(d);
		}

		paint(data);
		poll.add(function () {
			return mc.readStatus().then(paint);
		}, 8);

		return view;
	},

	renderBody: function (d) {
		var s = d.self || {};
		var isCap = s.role === 'cap';
		var bh = d.backhaul || {};
		var roam = d.roam || {};

		/* Wi-Fi：本机 SSID（来自 meshctl-status 实际读取） */
		var ssids = s.ssids || [];
		var wifiRows = ssids.length
			? ssids.map(function (x, i) {
				return '<tr><td>' + (i === 0 ? '2.4G / 5G' : 'SSID ' + (i + 1)) + '</td>' +
					'<td><b>' + mc.esc(x) + '</b></td>' +
					'<td>' + mc.badge(_('已启用'), 'label success') + '</td></tr>';
			}).join('')
			: '<tr><td colspan="3">' + _('本机未启用 AP（可能为纯回程节点）') + '</td></tr>';
		var wifiCard = mc.card(_('Wi-Fi 网络'),
			'<table class="table"><thead><tr><th>' + _('频段') + '</th><th>' + _('SSID') + '</th><th>' + _('状态') + '</th></tr></thead>' +
			'<tbody>' + wifiRows + '</tbody></table>');

		/* 回程 */
		var bhFacts = mc.kv([
			[_('回程方式'), bh.type === 'mesh' ? '802.11s Mesh（5GHz）' : (bh.type === 'wds' ? 'WDS' : _('无'))],
			[_('mesh ID'), mc.esc(bh.ssid)],
			[_('接口'), mc.esc(bh.iface || '—')],
			[_('有线优先'), bh.wired_priority ? mc.badge(_('是'), 'label') : mc.badge(_('否'), 'label')],
		]);

		/* 漫游 */
		var roamFacts = mc.kv([
			[_('无缝漫游'), roam.enabled ? mc.badge(_('已启用'), 'label success') : mc.badge(_('已禁用'), 'label warning')],
			[_('拒绝阈值'), mc.esc(roam.reject_rssi) + ' dBm'],
			[_('踢除阈值'), mc.esc(roam.kick_rssi) + ' dBm'],
			[_('滞回'), mc.esc(roam.hysteresis) + ' dB'],
		]);

		var roleNote = isCap
			? _('本机为主节点，Wi-Fi 配置在配网时设定，漫游参数全网统一。')
			: _('本机为子节点，Wi-Fi 与漫游配置由主节点通过 meshctl 下发；如需修改，请在主节点操作。');

		var note = '<div class="mc-hint" style="margin-bottom:12px">' + mc.esc(roleNote) + '</div>';

		return note + mc.grid([
			wifiCard,
			mc.card(_('回程配置'), bhFacts),
			mc.card(_('漫游参数'), roamFacts),
		], 320);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null,
});
