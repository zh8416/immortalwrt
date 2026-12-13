'use strict';
'require view';
'require fs';
'require poll';
'require meshctl.common as mc';

return view.extend({
	load: function () {
		return Promise.all([
			mc.readStatus(),
			fs.exec('/usr/sbin/meshctl-clients').catch(function () { return { stdout: '' }; }),
		]);
	},

	render: function (results) {
		var self = this;
		var data = results[0];
		var clientsRaw = results[1] && results[1].stdout ? results[1].stdout : '';
		var body = E('div', { id: 'meshctl-clients-body' });
		var view = E('div', { class: 'cbi-map' }, [
			mc.css(),
			E('h2', {}, [_('终端列表')]),
			E('div', { class: 'cbi-map-descr' }, [
				_('当前组网内的在线终端，来自主节点 DHCP 租约与主机表。'),
			]),
			E('div', { id: 'meshctl-clients-status' }),
			body,
		]);

		function paint(d, raw) {
			var sb = document.getElementById('meshctl-clients-status');
			if (sb) sb.innerHTML = '';
			if (!d) {
				body.innerHTML = mc.emptyHint();
				return;
			}
			if (sb) sb.appendChild(mc.statusBar(d));
			body.innerHTML = self.renderBody(d, raw);
		}

		paint(data, clientsRaw);
		poll.add(function () {
			return Promise.all([
				mc.readStatus(),
				fs.exec('/usr/sbin/meshctl-clients').catch(function () { return { stdout: '' }; }),
			]).then(function (r) {
				paint(r[0], r[1] && r[1].stdout ? r[1].stdout : '');
			});
		}, 8);

		return view;
	},

	renderBody: function (d, raw) {
		var clients = [];
		try {
			if (raw) clients = JSON.parse(raw) || [];
		} catch (e) {
			clients = [];
		}

		if (!clients.length) {
			return '<div class="mc-empty">' + _('暂无在线终端') + '</div>';
		}

		var rows = clients.map(function (c) {
			return '<tr>' +
				'<td>' + mc.esc(c.name || _('未知设备')) + '</td>' +
				'<td>' + mc.esc(c.ip || '—') + '</td>' +
				'<td>' + mc.esc(c.mac || '—') + '</td>' +
				'<td>' + mc.esc(c.ap || '—') + '</td>' +
				'</tr>';
		}).join('');

		return '<table class="table"><thead><tr>' +
			'<th>' + _('设备名') + '</th><th>IP</th><th>MAC</th><th>' + _('接入节点') + '</th>' +
			'</tr></thead><tbody>' + rows + '</tbody></table>' +
			'<div class="mc-hint">' + _('共') + ' ' + clients.length + ' ' + _('台在线终端') + '</div>';
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null,
});
