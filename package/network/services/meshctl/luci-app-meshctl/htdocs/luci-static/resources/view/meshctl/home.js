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
		var body = E('div', { id: 'meshctl-home-body' });

		var view = E('div', { class: 'cbi-map' }, [
			mc.css(),
			E('h2', {}, [_('组网总览')]),
			E('div', { class: 'cbi-map-descr' }, [
				_('本机角色、成员节点、回程链路与运行服务。所有数据来自 meshctl 实时状态。'),
			]),
			E('div', { id: 'meshctl-home-status' }),
			body,
		]);

		function paint(d) {
			var sb = document.getElementById('meshctl-home-status');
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
		var s = d.self || {};
		var bh = d.backhaul || {};
		var peer = bh.peer || {};
		var isCap = s.role === 'cap';

		/* 本机 */
		var selfFacts = mc.kv([
			[_('角色'), isCap
				? mc.badge(_('主节点 CAP'), 'label success')
				: (s.role === 're' ? mc.badge(_('子节点 RE'), 'label') : mc.badge(_('未配网'), 'label warning'))],
			[_('设备名称'), mc.esc(s.name)],
			[_('型号'), mc.esc(s.model || s.board)],
			[_('固件'), mc.esc(s.firmware)],
			[_('节点 ID'), mc.esc(s.node_id)],
			[_('LAN 地址'), mc.esc(s.br_ip)],
			[_('已配网'), s.configured ? mc.badge(_('是'), 'label success') : mc.badge(_('否'), 'label warning')],
			[_('上级 CAP'), isCap ? null : mc.esc(s.cap_ip)],
		]);

		/* 回程 */
		var sig = mc.signalBadge(peer.signal);
		var bhFacts = mc.kv([
			[_('回程类型'), mc.esc(bh.type === 'mesh' ? '802.11s Mesh' : (bh.type === 'wds' ? 'WDS' : _('无')))],
			[_('回程接口'), mc.esc(bh.iface || '—')],
			[_('桥内转发'), bh.in_bridge
				? mc.badge(_('是（走无线）'), 'label warning')
				: mc.badge(_('否（走有线）'), 'label success')],
			[_('对端 MAC'), mc.esc(peer.mac || '—')],
			[_('对端信号'), '<span class="' + sig[1] + '">' + mc.esc(sig[0]) + '</span>'],
			[_('接收字节'), mc.fmtBytes(peer.rx_bytes)],
			[_('发送字节'), mc.fmtBytes(peer.tx_bytes)],
		]);

		/* 漫游 */
		var roam = d.roam || {};
		var roamFacts = mc.kv([
			[_('无缝漫游'), roam.enabled ? mc.badge(_('已启用'), 'label success') : mc.badge(_('已禁用'), 'label')],
			[_('拒绝信号阈值'), mc.esc(roam.reject_rssi) + ' dBm'],
			[_('踢除信号阈值'), mc.esc(roam.kick_rssi) + ' dBm'],
			[_('滞回'), mc.esc(roam.hysteresis) + ' dB'],
			[_('本机 SSID'), (s.ssids || []).length
				? (s.ssids || []).map(function (x) { return mc.esc(x); }).join('、')
				: '—'],
		]);

		/* 服务 */
		var svcFacts = mc.kv((d.services || []).map(function (x) {
			return [mc.esc(x.name), x.running
				? mc.badge(_('运行中'), 'label success')
				: mc.badge(_('未运行'), 'label')];
		}));

		/* 配网 */
		var setup = d.setup || {};
		var setupFacts = mc.kv([
			[_('配网窗口'), setup.enabled ? mc.badge(_('已启用'), 'label') : mc.badge(_('已关闭'), 'label')],
			[_('窗口状态'), setup.active ? mc.badge(_('正在开放'), 'label warning') : mc.badge(_('未开放'), 'label')],
			[_('配网 SSID'), setup.active ? mc.esc(setup.ssid) : null],
			[_('配网页面'), setup.active && setup.url
				? '<a href="' + mc.esc(setup.url) + '" target="_blank">' + mc.esc(setup.url) + '</a>' : null],
		]);

		return mc.grid([
			mc.card(_('本机'), selfFacts),
			mc.card(_('回程链路'), bhFacts),
			mc.card(_('漫游'), roamFacts),
			mc.card(_('服务状态'), svcFacts),
			mc.card(_('配网'), setupFacts),
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null,
});
