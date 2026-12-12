'use strict';
'require view';
'require poll';
'require meshctl.common as mc';

return view.extend({
	load: function() {
		return mc.readStatus();
	},

	render: function(data) {
		var self = this;
		var body = E('div', { 'id': 'meshctl-overview-body' });

		var container = E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, [ _('无线组网 · 总览') ]),
			E('div', { 'class': 'cbi-map-descr' }, [
				_('本页只读，数据来自 meshctl-status，每 5 秒自动刷新。')
			]),
			body
		]);

		function paint(d) {
			body.innerHTML = d
				? self.renderBody(d)
				: '<div class="alert-message warning">' +
				  _('读取状态失败：meshctl-status 未安装或输出异常。') + '</div>';
		}

		paint(data);

		poll.add(function() {
			return mc.readStatus().then(paint);
		}, 5);

		return container;
	},

	renderBody: function(d) {
		var s = d.self || {}, bh = d.backhaul || {}, p = bh.peer || {};
		var wired = d.wired || {};
		var summary = mc.backhaulSummary(d);
		var sig = mc.signalBadge(p.signal);

		/* ---- 本机 ---- */
		var roleBadge = (s.role === 'cap')
			? mc.badge(_('主节点 CAP'), 'label success')
			: mc.badge(_('子节点 RE'), 'label');

		var nodeCard = mc.card(_('本机'), mc.kv([
			[ _('角色'), roleBadge + (s.auto_role ? ' ' + mc.badge(_('自动判定'), 'label') : '') ],
			[ _('节点 ID'), mc.esc(s.node_id || '—') ],
			[ _('型号'), mc.esc(s.board || '—') ],
			[ _('驱动'), (s.drivers || []).map(function(x) { return mc.badge(x, 'label'); }).join(' ') || '—' ],
			[ _('地址'), mc.esc(s.br_ip || '—') ],
			[ _('已配置'), s.role === 'cap' ? null
				: (s.configured ? mc.badge(_('是'), 'label success') : mc.badge(_('否'), 'label warning')) ],
			[ _('上级 CAP'), s.role === 'cap' ? null : mc.esc(s.cap_ip || '—') ]
		]));

		/* ---- 回程 ---- */
		var bhCard = mc.card(_('回程'), mc.kv([
			[ _('当前'), mc.badge(summary.text, summary.cls) ],
			[ _('接口'), mc.esc(bh.iface || '—') ],
			[ _('网络名'), mc.esc(bh.ssid || '—') ],
			[ _('对端'), mc.esc(p.mac || '—') ],
			[ _('信号'), '<span class="' + sig[1] + '">' + mc.esc(sig[0]) + '</span>' +
			             (p.signal_avg != null ? ' <span style="opacity:.6">(' + _('均值') + ' ' + p.signal_avg + ')</span>' : '') ],
			[ _('当前速率'), p.tx_bitrate != null ? mc.esc(p.tx_bitrate + ' Mbps') : '—' ],
			[ _('收发'), mc.esc(mc.fmtBytes(p.rx_bytes) + ' / ' + mc.fmtBytes(p.tx_bytes)) ],
			[ _('空闲'), p.inactive_ms != null ? mc.esc(p.inactive_ms + ' ms') : '—' ]
		]) + '<div style="margin-top:10px;font-size:12px;opacity:.7;line-height:1.5">' +
		     mc.esc(summary.detail) + '</div>');

		/* ---- 有线 ---- */
		var ports = (wired.ports || []).map(function(pt) {
			return mc.badge(pt.name + ' ' + (pt.state === 'up' ? _('已连接') : _('未连接')),
				pt.state === 'up' ? 'label success' : 'label');
		}).join(' ');

		var wiredCard = mc.card(_('有线'), mc.kv([
			[ _('状态'), wired.up ? mc.badge(_('网线在位'), 'label success') : mc.badge(_('无网线'), 'label') ],
			[ _('策略'), bh.wired_priority ? mc.badge(_('有线优先'), 'label') : mc.badge(_('无线优先'), 'label') ]
		]) + '<div style="margin-top:10px;line-height:2">' + (ports || '—') + '</div>');

		/* ---- 服务 ---- */
		var svcRows = (d.services || []).map(function(x) {
			return mc.badge(x.name, x.running ? 'label success' : 'label danger');
		}).join(' ');

		var svcCard = mc.card(_('服务'), '<div style="line-height:2.2">' + (svcRows || '—') + '</div>');

		/* ---- 漫游 ---- */
		var roam = d.roam || {};
		var roamCard = mc.card(_('漫游'), mc.kv([
			[ _('开关'), roam.enabled ? mc.badge(_('启用'), 'label success') : mc.badge(_('停用'), 'label') ],
			[ _('踢除阈值'), roam.kick_rssi != null ? mc.esc(roam.kick_rssi + ' dBm') : '—' ],
			[ _('拒绝阈值'), roam.reject_rssi != null ? mc.esc(roam.reject_rssi + ' dBm') : '—' ],
			[ _('迟滞'), roam.hysteresis != null ? mc.esc(roam.hysteresis + ' dB') : '—' ],
			[ _('心跳超时'), d.heartbeat_timeout != null ? mc.esc(d.heartbeat_timeout + ' s') : '—' ]
		]));

		return mc.grid([ nodeCard, bhCard, wiredCard, svcCard, roamCard ])
		     + this.renderTopology(d);
	},

	renderTopology: function(d) {
		var topo = d.topology;
		if (!topo || !topo.nodes || !topo.nodes.length)
			return '';

		/* 用设备自己的时间：浏览器/电脑与路由器时钟经常不一致（实测差 1 小时），
		   混用两个时钟会把"刚刚上报"算成"1 小时前" */
		var now = (d.now != null) ? d.now : Math.floor(Date.now() / 1000);
		var selfId = (d.self || {}).node_id;

		var rows = topo.nodes.map(function(n) {
			/* seen 是 CAP 的本地接收时间（可靠）；timestamp 是节点自报时钟
			   （实测两台 RE 相差可达 1 小时），优先用 seen 判断新鲜度 */
			var ref = (n.seen != null) ? n.seen : n.timestamp;
			var age = ref ? (now - ref) : null;
			var ageTxt = (age == null) ? '—'
				: (age < 90 ? _('刚刚') : (age < 3600 ? Math.round(age / 60) + ' ' + _('分钟前')
				: Math.round(age / 3600) + ' ' + _('小时前')));
			var stale = (age != null && age > 300);
			var rs = mc.signalBadge(n.rssi);

			return '<tr>' +
				'<td>' + mc.esc(n.id || '—') +
					(n.id === selfId ? ' ' + mc.badge(_('本机'), 'label') : '') + '</td>' +
				'<td>' + mc.esc(n.role || '—') + '</td>' +
				'<td>' + mc.esc(n.board || '—') + '</td>' +
				'<td>' + mc.esc(n.driver || '—') + '</td>' +
				'<td><span class="' + rs[1] + '">' + mc.esc(rs[0]) + '</span></td>' +
				'<td>' + (n.load != null ? mc.esc(n.load) : '—') + '</td>' +
				'<td>' + (n.clients != null ? mc.esc(n.clients) : '—') + '</td>' +
				'<td>' + (stale ? mc.badge(ageTxt, 'label warning') : mc.esc(ageTxt)) + '</td>' +
			'</tr>';
		}).join('');

		return '<h3 style="margin-top:8px">' + _('拓扑节点') + '</h3>' +
			'<table class="table"><thead><tr>' +
				'<th>' + _('节点') + '</th><th>' + _('角色') + '</th><th>' + _('型号') + '</th>' +
				'<th>' + _('驱动') + '</th><th>' + _('信号') + '</th><th>' + _('负载') + '</th>' +
				'<th>' + _('终端') + '</th><th>' + _('上报') + '</th>' +
			'</tr></thead><tbody>' + rows + '</tbody></table>' +
			'<div class="cbi-map-descr" style="margin-top:8px">' +
				_('信号为各节点自报值，当前实现尚未采集真实 RSSI（固定 -70），仅作占位；') +
				_('上报时间以主节点本地接收时间为准，不受各节点时钟差异影响。') +
			'</div>';
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
