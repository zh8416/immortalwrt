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
		var body = E('div', { id: 'meshctl-advanced-body' });
		var view = E('div', { class: 'cbi-map' }, [
			mc.css(),
			E('h2', {}, [_('高级设置')]),
			E('div', { class: 'cbi-map-descr' }, [
				_('回程自检、网络服务与配网窗口状态。详细排障请见「网络 → 回程诊断」。'),
			]),
			E('div', { id: 'meshctl-advanced-status' }),
			body,
		]);

		function paint(d) {
			var sb = document.getElementById('meshctl-advanced-status');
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
		var bh = d.backhaul || {};
		var peer = bh.peer || {};
		var wired = d.wired || {};
		var isCap = s.role === 'cap';

		/* 开局自检 */
		var checks = [
			[s.role === 'cap' || s.role === 're', _('节点角色已确定') + ' — ' + mc.roleText(s.role)],
			[s.configured, _('已完成配网')],
			[!!(s.drivers || []).length, _('无线驱动') + ' — ' + (s.drivers || []).join(', ')],
			[!!(s.ssids || []).length, _('SSID 已配置') + ' — ' + (s.ssids || []).join(', ')],
			[!!bh.iface, _('回程接口') + ' — ' + (bh.iface || '—')],
			[peer.mac && peer.mac !== '', _('mesh 对端已建立') + ' — ' + (peer.mac || '—')],
		];
		var checkHtml = checks.map(function (c) {
			return '<div class="' + (c[0] ? 'mc-check-ok' : 'mc-check-fail') + '">' +
				(c[0] ? '✓ ' : '✗ ') + mc.esc(c[1]) + '</div>';
		}).join('');

		/* 有线端口 */
		var ports = (wired.ports || []).map(function (p) {
			return [mc.esc(p.name), p.state === 'up'
				? mc.badge(_('已连接'), 'label success') : mc.badge(_('未连接'), 'label')];
		});
		var portCard = mc.card(_('有线端口'), mc.kv(ports));

		/* 服务 */
		var svcCard = mc.card(_('meshctl 服务'), mc.kv((d.services || []).map(function (x) {
			return [mc.esc(x.name), x.running
				? mc.badge(_('运行中'), 'label success') : mc.badge(_('未运行'), 'label')];
		})));

		/* 系统信息 */
		var sysFacts = mc.kv([
			[_('型号'), mc.esc(s.model || s.board)],
			[_('固件'), mc.esc(s.firmware)],
			[_('节点 ID'), mc.esc(s.node_id)],
			[_('心跳超时'), mc.esc(d.heartbeat_timeout) + ' 秒'],
		]);

		/* 链路日志 */
		var uplog = (d.uplink_log || []).slice().reverse();
		var logHtml = uplog.length
			? '<pre style="max-height:220px;overflow:auto;font-size:12px;line-height:1.5;white-space:pre-wrap;word-break:break-all;margin:0">' +
				mc.esc(uplog.map(function (r) { return r.t || ''; }).join('\n')) + '</pre>'
			: '<div style="opacity:.6">' + (isCap
				? _('主节点不运行回程切换守护')
				: _('暂无回程切换记录')) + '</div>';

		var diagLink = '<div class="mc-hint" style="margin-bottom:12px">' +
			_('详细状态与原始 JSON 快照') + '：<a href="' + L.url('admin', 'network', 'meshctl') + '">' +
			_('打开回程诊断') + '</a></div>';

		return diagLink +
			mc.grid([
				mc.card(_('开局自检'), checkHtml),
				mc.card(_('系统信息'), sysFacts),
				portCard,
				svcCard,
			], 300) +
			'<h3>' + _('回程切换历史') + '</h3>' +
			'<div class="cbi-map-descr">' + _('addif=无线口入桥，delif=切回有线防环。') + '</div>' +
			'<div class="mc-card" style="border:1px solid var(--border-color-low,#d4d4d4);border-radius:6px;padding:12px 14px">' + logHtml + '</div>';
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null,
});
