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
		var body = E('div', { 'id': 'meshctl-diagnose-body' });

		var container = E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, [ _('无线组网 · 状态与诊断') ]),
			E('div', { 'class': 'cbi-map-descr' }, [
				_('本机角色、回程链路、切换历史与日志。拓扑/终端管理见「网络 → Mesh」，本页只用于排障。')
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
		var bh = d.backhaul || {};

		/* ---- 切换历史（日志按时间正序，展示时倒序） ---- */
		var log = (d.uplink_log || []).slice().reverse();
		var isCap = ((d.self || {}).role === 'cap');
		var emptyHint = isCap
			? _('主节点不运行回程守护（有线/无线切换只发生在子节点上）')
			: _('暂无记录（守护未启动或尚未发生切换）');

		var logRows = log.length
			? log.map(function(row) {
				var t = row.t || '';
				var m = t.match(/^(\d{2}:\d{2}:\d{2})\s+(.*)$/);
				var time = m ? m[1] : '—';
				var msg = m ? m[2] : t;
				var cls = /addif/.test(msg) ? 'label warning'
				        : (/delif/.test(msg) ? 'label success'
				        : (/error|fail|no /i.test(msg) ? 'label danger' : 'label'));
				return '<tr><td style="white-space:nowrap;width:1%">' + mc.esc(time) + '</td>' +
					'<td>' + mc.esc(msg) + '</td>' +
					'<td style="width:1%"><span class="' + cls + '">' +
						(/addif/.test(msg) ? _('切无线') : (/delif/.test(msg) ? _('切有线') : _('事件'))) +
					'</span></td></tr>';
			}).join('')
			: '<tr><td colspan="3" style="opacity:.6">' + emptyHint + '</td></tr>';

		var logCard = '<h3>' + _('回程切换历史') + '</h3>' +
			'<div class="cbi-map-descr" style="margin-bottom:6px">' +
				_('每次 addif 表示无线口入桥（开始走无线），delif 表示摘桥（切回有线、破环）。') +
			'</div>' +
			'<table class="table"><thead><tr>' +
				'<th>' + _('时间') + '</th><th>' + _('事件') + '</th><th>' + _('动作') + '</th>' +
			'</tr></thead><tbody>' + logRows + '</tbody></table>';

		/* ---- 链路要点 ---- */
		var sig = mc.signalBadge((bh.peer || {}).signal);
		var facts = mc.kv([
			[ _('回程接口'), mc.esc(bh.iface || _('无（该机型不做无线回程）')) ],
			[ _('桥内转发'), bh.in_bridge ? mc.badge(_('是（走无线）'), 'label warning')
			                            : mc.badge(_('否（走有线）'), 'label success') ],
			[ _('mesh 对端'), mc.esc((bh.peer || {}).mac || '—') +
				' / ' + (bh.peer_count != null ? bh.peer_count : 0) + ' ' + _('个') ],
			[ _('对端信号'), '<span class="' + sig[1] + '">' + mc.esc(sig[0]) + '</span>' ],
			[ _('桥设备'), mc.esc((d.self || {}).brdev || '—') ]
		]);

		/* ---- 本机与服务（原总览页的信息，合并到这里） ---- */
		var s = d.self || {};
		var isCap = s.role === 'cap';
		var selfFacts = mc.kv([
			[ _('角色'), isCap ? mc.badge(_('主节点 CAP'), 'label success')
			                  : mc.badge(_('子节点 RE'), 'label') ],
			[ _('节点 ID'), mc.esc(s.node_id || '—') ],
			[ _('型号'), mc.esc(s.board || '—') ],
			[ _('驱动'), (s.drivers || []).map(function(x) { return mc.badge(x, 'label'); }).join(' ') || '—' ],
			[ _('地址'), mc.esc(s.br_ip || '—') ],
			[ _('上级 CAP'), isCap ? null : mc.esc(s.cap_ip || '—') ]
		]);
		var svcFacts = mc.kv((d.services || []).map(function(x) {
			return [ mc.esc(x.name), x.running ? mc.badge(_('运行中'), 'label success')
			                                 : mc.badge(_('未运行'), 'label warning') ];
		}));

		/* ---- 配网状态（新设备未配置时开放配网 AP） ---- */
		var setup = d.setup || {};
		var setupFacts = mc.kv([
			[ _('已配网'), (s.configured != null)
				? (s.configured ? mc.badge(_('是'), 'label success') : mc.badge(_('否'), 'label warning'))
				: '—' ],
			[ _('配网窗口'), setup.enabled ? mc.badge(_('已启用'), 'label') : mc.badge(_('已关闭'), 'label') ],
			[ _('窗口状态'), setup.active ? mc.badge(_('正在开放'), 'label warning')
			                            : mc.badge(_('未开放'), 'label') ],
			[ _('配网 SSID'), setup.active ? mc.esc(setup.ssid || '—') : null ],
			[ _('配网页面'), setup.active && setup.url
				? '<a href="' + mc.esc(setup.url) + '" target="_blank">' + mc.esc(setup.url) + '</a>'
				: null ]
		]);

		/* ---- 系统日志 ---- */
		var sys = (d.syslog || []).slice().reverse();
		var sysHtml = sys.length
			? '<pre style="max-height:340px;overflow:auto;font-size:12px;line-height:1.5;' +
			  'white-space:pre-wrap;word-break:break-all;margin:0">' +
			  mc.esc(sys.map(function(r) { return r.t || ''; }).join('\n')) + '</pre>'
			: '<div style="opacity:.6">' + _('暂无日志') + '</div>';

		/* ---- 原始快照 ---- */
		var raw = JSON.stringify(d, null, 2);

		var rawCard = '<h3>' + _('原始状态快照') + '</h3>' +
			'<details><summary style="cursor:pointer;opacity:.8">' +
				_('展开 JSON（meshctl-status 输出）') + '</summary>' +
			'<pre style="max-height:420px;overflow:auto;font-size:12px;line-height:1.45;' +
			'white-space:pre-wrap;word-break:break-all;margin-top:8px">' + mc.esc(raw) + '</pre></details>';

		return mc.grid([
				mc.card(_('本机'), selfFacts),
				mc.card(_('链路要点'), facts),
				mc.card(_('服务状态'), svcFacts),
				mc.card(_('配网状态'), setupFacts)
			])
		     + logCard
		     + '<h3 style="margin-top:18px">' + _('系统日志') + '</h3>' +
		       '<div class="cbi-map-descr" style="margin-bottom:6px">' +
		         _('logread -e meshctl，最近 20 条') + '</div>' + sysHtml
		     + rawCard;
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
