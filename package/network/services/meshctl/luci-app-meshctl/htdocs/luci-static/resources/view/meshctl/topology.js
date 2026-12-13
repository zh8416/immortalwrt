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
		var body = E('div', { id: 'meshctl-topo-body' });
		var view = E('div', { class: 'cbi-map' }, [
			mc.css(),
			E('h2', {}, [_('网络拓扑')]),
			E('div', { class: 'cbi-map-descr' }, [
				_('主节点与各子节点通过 802.11s mesh 回程互联，实时反映心跳与信号。'),
			]),
			E('div', { id: 'meshctl-topo-status' }),
			body,
		]);

		function paint(d) {
			var sb = document.getElementById('meshctl-topo-status');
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
		}, 5);

		return view;
	},

	renderBody: function (d) {
		var self = d.self || {};
		var topo = d.topology || {};
		var nodes = topo.nodes || [];
		var updated = topo.updated || d.now;

		if (!nodes.length) {
			return '<div class="mc-empty">' + _('暂无拓扑数据（meshctl-server 未运行或尚未同步）') + '</div>';
		}

		var W = 900, capX = W / 2, capY = 90, reY = 300;
		var reNodes = nodes.filter(function (n) {
			return n.role === 're' || (n.id || '').indexOf('re-') === 0;
		});
		var capNode = nodes.filter(function (n) {
			return n.role === 'cap' || (n.id || '').indexOf('cap-') === 0;
		})[0] || { id: 'cap-' + (self.node_id || ''), role: 'cap', board: self.board, rssi: 0 };

		var svg = '<div class="mc-topo-wrap"><svg viewBox="0 0 ' + W + ' ' + (reY + 100) + '" xmlns="http://www.w3.org/2000/svg">';

		/* 连线：CAP -> 各 RE */
		var span = reNodes.length > 1 ? Math.min(260, 620 / reNodes.length) : 0;
		reNodes.forEach(function (n, i) {
			var x = reNodes.length === 1 ? capX : capX - (reNodes.length - 1) * span / 2 + i * span;
			var sigCls = n.rssi >= -67 ? 'mc-sig-good' : (n.rssi >= -75 ? 'mc-sig-mid' : 'mc-sig-bad');
			svg += '<line class="mc-link mc-aplink mc-wireless ' + sigCls + '" x1="' + capX + '" y1="' + (capY + 46) +
				'" x2="' + x + '" y2="' + (reY - 46) + '"/>';
			if (n.rssi != null && n.rssi !== 0) {
				svg += '<text x="' + ((capX + x) / 2) + '" y="' + ((capY + reY) / 2) +
					'" text-anchor="middle" font-size="11" fill="var(--mc-muted,#90a4ae)">' + n.rssi + ' dBm</text>';
			}
		});

		/* CAP 节点 */
		svg += this.nodeSvg(capX, capY, 46,
			_('主节点') + ' · ' + (capNode.board || self.board || '').split(',').pop(),
			self.name || 'OWRT',
			self.br_ip ? String(self.br_ip).split('/')[0] : '',
			'mc-cap');
		/* RE 节点 */
		reNodes.forEach(function (n, i) {
			var x = reNodes.length === 1 ? capX : capX - (reNodes.length - 1) * span / 2 + i * span;
			var label = (n.board || '').split(',').pop() || n.id;
			svg += '<g class="mc-node" transform="translate(' + x + ',' + reY + ')">' +
				'<rect x="-46" y="-46" width="92" height="92" rx="10" fill="var(--mc-bg,#fff)" stroke="var(--mc-border,#c7d2e3)" stroke-width="2"/>' +
				'<text class="mc-label" y="8">' + mc.esc(label) + '</text>' +
				'<text class="mc-sub" y="26">' + mc.esc(n.id || '') + '</text>' +
				'<text class="mc-sub" y="42" fill="var(--mc-success,#2e7d32)">' + _('子节点') + '</text>' +
				'</g>';
		});
		svg += '</svg></div>';

		/* 节点明细表 */
		var rows = nodes.map(function (n) {
			var role = n.role === 'cap' ? _('主节点') : (n.role === 're' ? _('子节点') : mc.esc(n.role || '—'));
			var online = n.seen ? mc.badge(_('在线'), 'label success') : mc.badge(_('本机'), 'label');
			return '<tr>' +
				'<td>' + mc.esc(n.id || '—') + '</td>' +
				'<td>' + role + '</td>' +
				'<td>' + mc.esc((n.board || '').split(',').pop() || '—') + '</td>' +
				'<td>' + (n.rssi ? n.rssi + ' dBm' : '—') + '</td>' +
				'<td>' + (n.uptime ? mc.fmtUptime(n.uptime) : '—') + '</td>' +
				'<td>' + online + '</td>' +
				'</tr>';
		}).join('');

		var table = '<h3>' + _('节点列表') + '</h3>' +
			'<table class="table"><thead><tr>' +
			'<th>' + _('节点 ID') + '</th><th>' + _('角色') + '</th><th>' + _('型号') + '</th>' +
			'<th>' + _('信号') + '</th><th>' + _('运行时间') + '</th><th>' + _('状态') + '</th>' +
			'</tr></thead><tbody>' + rows + '</tbody></table>';

		var footer = '<div class="mc-hint">' + _('拓扑更新于') + ' ' + mc.esc(mc.fmtUptime(Math.max(0, (d.now || 0) - (updated || 0)))) + _('前') + '</div>';

		return svg + table + footer;
	},

	nodeSvg: function (x, y, r, label, sub, ip, cls) {
		var parts = String(label || '').split('·');
		var role = (parts[0] || '').trim();
		var model = (parts[1] || '').trim();
		return '<g class="mc-node" transform="translate(' + x + ',' + y + ')">' +
			'<circle r="' + r + '" fill="var(--mc-primary,#1565c0)" opacity="0.12"/>' +
			'<circle r="' + (r - 10) + '" fill="var(--mc-primary,#1565c0)"/>' +
			'<text class="mc-label" y="-2" fill="#fff" font-size="13">' + mc.esc(role) + '</text>' +
			'<text x="0" y="16" text-anchor="middle" fill="#fff" font-size="11">' + mc.esc(model) + '</text>' +
			'<text class="mc-sub" y="' + (r + 18) + '">' + mc.esc(sub) + '</text>' +
			'<text class="mc-sub" y="' + (r + 34) + '">' + mc.esc(ip) + '</text>' +
			'</g>';
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null,
});
