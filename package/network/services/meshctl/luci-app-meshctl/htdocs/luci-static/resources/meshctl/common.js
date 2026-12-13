'use strict';
'require baseclass';
'require fs';
'require ui';

/*
 * meshctl LuCI 自有前端公共模块。
 * 数据源：/usr/sbin/meshctl-status（只读 JSON 快照），不依赖任何第三方守护。
 * 采用 baseclass.extend 以兼容 'require meshctl.common as mc'（LuCI 期望构造函数）。
 */

var STATUS_CMD = '/usr/sbin/meshctl-status';
var CSS_VER = '20261214a';

function css() {
	return E('link', {
		rel: 'stylesheet',
		href: L.resource('meshctl/meshctl.css') + '?v=' + CSS_VER,
	});
}

return baseclass.extend({
	STATUS_CMD: STATUS_CMD,

	css: css,

	/* 只读状态快照；命令缺失或 JSON 非法时返回 null，由页面提示 */
	readStatus: function () {
		return fs
			.exec(STATUS_CMD)
			.then(function (res) {
				if (!res || res.code !== 0 || !res.stdout) return null;
				try {
					return JSON.parse(res.stdout);
				} catch (e) {
					console.warn('meshctl-status 输出非法 JSON: ' + e);
					return null;
				}
			})
			.catch(function () {
				return null;
			});
	},

	/* 角色文案：cap=主节点，re=子节点，其余=未配网 */
	roleText: function (role) {
		if (role === 'cap') return _('主节点');
		if (role === 're') return _('子节点');
		return _('未配网');
	},

	roleBadge: function (role) {
		var cls =
			role === 'cap' ? 'mc-badge mc-badge-cap' :
			role === 're' ? 'mc-badge mc-badge-sap' :
			'mc-badge mc-badge-unconfigured';
		return E('span', { class: cls }, this.roleText(role));
	},

	esc: function (s) {
		return String(s == null ? '' : s)
			.replace(/&/g, '&amp;').replace(/</g, '&lt;')
			.replace(/>/g, '&gt;').replace(/"/g, '&quot;');
	},

	fmtBytes: function (n) {
		if (n == null || isNaN(n)) return '—';
		var u = ['B', 'KB', 'MB', 'GB', 'TB'], i = 0;
		while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
		return (i === 0 ? n : n.toFixed(1)) + ' ' + u[i];
	},

	fmtUptime: function (sec) {
		if (sec == null || isNaN(sec)) return '—';
		sec = Math.floor(+sec);
		var d = Math.floor(sec / 86400);
		var h = Math.floor((sec % 86400) / 3600);
		var m = Math.floor((sec % 3600) / 60);
		if (d > 0) return d + _('天') + h + _('小时');
		if (h > 0) return h + _('小时') + m + _('分');
		return m + _('分');
	},

	signalBadge: function (dbm) {
		if (dbm == null || isNaN(dbm)) return ['—', 'label'];
		var txt = dbm + ' dBm';
		if (dbm >= -55) return [txt + ' ' + _('优'), 'label success'];
		if (dbm >= -67) return [txt + ' ' + _('良'), 'label success'];
		if (dbm >= -75) return [txt + ' ' + _('一般'), 'label warning'];
		return [txt + ' ' + _('差'), 'label danger'];
	},

	badge: function (text, cls) {
		return '<span class="' + (cls || 'label') + '">' + this.esc(text) + '</span>';
	},

	card: function (title, bodyHtml, extraClass) {
		return '' +
			'<div class="mc-card ' + (extraClass || '') + '" style="border:1px solid var(--border-color-low,#d4d4d4);' +
			'border-radius:6px;padding:12px 14px;background:var(--background-color-high,transparent)">' +
				'<div style="font-size:12px;letter-spacing:.04em;text-transform:uppercase;' +
				'opacity:.65;margin-bottom:8px">' + this.esc(title) + '</div>' +
				'<div class="mc-card-body">' + bodyHtml + '</div>' +
			'</div>';
	},

	kv: function (rows) {
		var out = '<table style="width:100%;border:none"><tbody>';
		rows.forEach(function (r) {
			if (r[1] == null) return;
			out += '<tr>' +
				'<td style="border:none;padding:2px 10px 2px 0;white-space:nowrap;opacity:.7;width:1%">' + r[0] + '</td>' +
				'<td style="border:none;padding:2px 0;word-break:break-all">' + r[1] + '</td>' +
			'</tr>';
		});
		return out + '</tbody></table>';
	},

	grid: function (cards, cols) {
		var min = cols || 260;
		return '<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(' + min + 'px,1fr));' +
			'gap:12px;margin-bottom:16px">' + cards.join('') + '</div>';
	},

	/* 顶部状态条：角色 / 设备 / IP / 成员 AP / 客户端 / 漫游 */
	statusBar: function (d) {
		var s = d.self || {};
		var roamOn = !!(d.roam && d.roam.enabled);
		var peers = d.peers_online || 0;
		var peersTotal = d.peers_total || 0;
		var brIp = String(s.br_ip || '-').split('/')[0];
		return E('div', { class: 'mc-statusbar' }, [
			E('span', { class: 'mc-item' }, [_('角色'), this.roleBadge(s.role)]),
			E('span', { class: 'mc-item' }, [_('设备'), E('b', {}, s.name || '-')]),
			E('span', { class: 'mc-item' }, [_('IP 地址'), E('b', {}, brIp)]),
			E('span', { class: 'mc-item' }, [_('成员 AP'), E('b', {}, peers + ' / ' + peersTotal)]),
			E('span', { class: 'mc-item' }, [_('客户端'), E('b', {}, '' + (d.clients_total || 0))]),
			E('span', { class: 'mc-item' }, [
				_('无缝漫游'),
				E('span', { class: 'mc-badge ' + (roamOn ? 'mc-badge-on' : 'mc-badge-off') },
					roamOn ? _('已启用') : _('已禁用')),
			]),
		]);
	},

	/* 未读到状态时的统一提示 */
	emptyHint: function () {
		return '<div class="alert-message warning">' +
			_('读取状态失败：meshctl-status 未安装或输出异常。') + '</div>';
	},

	notify: function (kind, msg) {
		ui.showNotification(msg, kind === 'error' ? 'error' : 'info');
	},
});
