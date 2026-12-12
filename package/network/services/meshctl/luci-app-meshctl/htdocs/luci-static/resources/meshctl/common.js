'use strict';
'require fs';

/* meshctl LuCI 公共工具：只做展示层格式化，不含业务逻辑 */

var STATUS_CMD = '/usr/sbin/meshctl-status';

return {
	STATUS_CMD: STATUS_CMD,

	/* 读取状态快照；命令不存在或返回非法 JSON 时返回 null（由页面提示） */
	readStatus: function() {
		return fs.exec(STATUS_CMD).then(function(res) {
			if (!res || res.code !== 0 || !res.stdout)
				return null;
			try {
				return JSON.parse(res.stdout);
			} catch (e) {
				console.warn('meshctl-status 输出非法 JSON: ' + e);
				return null;
			}
		}).catch(function() { return null; });
	},

	esc: function(s) {
		return String(s == null ? '' : s)
			.replace(/&/g, '&amp;').replace(/</g, '&lt;')
			.replace(/>/g, '&gt;').replace(/"/g, '&quot;');
	},

	fmtBytes: function(n) {
		if (n == null || isNaN(n)) return '—';
		var u = [ 'B', 'KB', 'MB', 'GB', 'TB' ], i = 0;
		while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
		return (i === 0 ? n : n.toFixed(1)) + ' ' + u[i];
	},

	/* 信号强度 → 文字 + LuCI 标签样式（与 -70dBm 的漫游阈值口径一致） */
	signalBadge: function(dbm) {
		if (dbm == null || isNaN(dbm)) return [ '—', 'label' ];
		var txt = dbm + ' dBm';
		if (dbm >= -55) return [ txt + ' 优', 'label success' ];
		if (dbm >= -67) return [ txt + ' 良', 'label success' ];
		if (dbm >= -75) return [ txt + ' 一般', 'label warning' ];
		return [ txt + ' 差', 'label danger' ];
	},

	badge: function(text, cls) {
		return '<span class="' + (cls || 'label') + '">' + this.esc(text) + '</span>';
	},

	card: function(title, bodyHtml, extraClass) {
		return '' +
			'<div class="meshctl-card ' + (extraClass || '') + '" style="border:1px solid var(--border-color-low,#d4d4d4);' +
			'border-radius:6px;padding:12px 14px;background:var(--background-color-high,transparent)">' +
				'<div style="font-size:12px;letter-spacing:.04em;text-transform:uppercase;' +
				'opacity:.65;margin-bottom:8px">' + this.esc(title) + '</div>' +
				'<div class="meshctl-card-body">' + bodyHtml + '</div>' +
			'</div>';
	},

	kv: function(rows) {
		var out = '<table style="width:100%;border:none"><tbody>';
		rows.forEach(function(r) {
			if (r[1] == null) return;
			out += '<tr>' +
				'<td style="border:none;padding:2px 10px 2px 0;white-space:nowrap;opacity:.7;width:1%">' + r[0] + '</td>' +
				'<td style="border:none;padding:2px 0;word-break:break-all">' + r[1] + '</td>' +
			'</tr>';
		});
		return out + '</tbody></table>';
	},

	grid: function(cards) {
		return '<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));' +
			'gap:12px;margin-bottom:16px">' + cards.join('') + '</div>';
	},

	/* 回程是否在承载数据：in_bridge=true 表示无线口在桥里（走无线），false 表示走有线 */
	backhaulSummary: function(d) {
		var bh = d.backhaul || {};
		if (!bh.iface)
			return { text: '无无线回程接口', cls: 'label', detail: '该机型不参与无线回程（驱动不支持 mesh）' };
		if (bh.in_bridge)
			return { text: '无线回程（' + bh.type + '）', cls: 'label warning',
			         detail: bh.iface + ' 已在 ' + (d.self.brdev || 'br-lan') + ' 中转发' };
		return { text: '有线回程', cls: 'label success',
		         detail: bh.iface + ' 保持关联但未入桥，无线不承载数据（防环）' };
	}
};
