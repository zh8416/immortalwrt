# 小米 BE7000 / BE10000 ImmortalWrt 7.3 与定制构建（v2027.01 草稿）

> 非官方固件，基于 [VIKINGYFY/immortalwrt](https://github.com/VIKINGYFY/immortalwrt) 上游构建，面向小米 BE7000 / BE10000（另含 AX1800 / AX3600-stock）。刷机有风险，请先备份并自行承担风险。

## 一、分支说明

| 分支 | 内核 / 架构 | 定位 |
|---|---|---|
| `owrt`（默认） | Linux 6.18 / `aarch64_cortex-a53` | 日常主线，跟随上游 `VIKINGYFY/immortalwrt:owrt`，叠加本仓库的本地定制与 CI |
| `owrt-7.3` | Linux 7.3.11 / `aarch64_cortex-a53` | 7.3 测试线，移植 6.18 新 PPE/EDMA 驱动栈与 bridge flowtable，用于 BE7000 / BE10000 的 7.3 适配 |

其它实验/诊断分支不属日常固件发布主线，不在此展开。

## 二、相对 VIKING 上游 `owrt` 的定制内容

### 两分支共有（`owrt` 与 `owrt-7.3`）

- **CI/CD 工作流**：四版本每日固件编译（none / openclash / honk / all）、`5-编译7.3测试固件` / `6-编译7.3测试固件-BE10000` 测试构建、手动编译固件、单包编译、软件包依赖检查等（详见下文）。
- **小米控制（`luci-app-xiaomi-controller`）**：
  - 该包主体来自上游 VIKING，**风扇（EMC2305）+ RGB 氛围灯**（BE10000 / BE10000 ES）与 **NFC**（BE7000 / BE10000，按设备树 `miwifi,nfc` 节点判断）均为上游既有功能，本仓库未改动其逻辑；
  - 本仓库**仅新增 BE7000 专属的双频/三频（single/dual）5 GHz 射频模式切换**：配套 `be7000-radio` 服务、`rpcd/be7000.radio` 接口、`be7000_radio` 配置及 ath12k `305-be7000-radio-mode.patch` 补丁；
  - 现有按机型精确闸门的逻辑全部保留：射频模式切换只对 `xiaomi,be7000` 生效；风扇/氛围灯只对 `xiaomi,be10000(-es)?` 生效；NFC 需机型匹配且设备树存在节点，互不串台。
- **Wi-Fi 默认配置**：`mac80211.uc` 按 `OWRT-<厂商>-<型号>-<频段>` 动态生成默认 SSID（例如 `OWRT-Xiaomi-BE7000-2.4G`），避免被固定 SSID 覆盖；BE7000 另有专属默认脚本（见第四节）。
- **软件源与 APK**：
  - 默认镜像源切换为 `https://mirrors.pku.edu.cn/immortalwrt`，并内置第三方源公钥；
  - 回移 OpenWrt PR #27078 的 0102/0103 补丁，修复 apk libuclient 后端 3xx 重定向报 I/O error 及 Connection: close 崩溃（上游合入后移除）。
- **构建辅助**：定制 `feeds.conf.default`（honk/kenzok/jell/vantage/adg 等第三方源）、常用 config（`all.config`、`min.config` 等）、BE7000 `ipq-wifi` board 数据与 ath12k 补丁（`305-be7000-radio-mode`、`911-be7000-htc-radio-count`）。

### `owrt-7.3` 专属

- 内核升级到 **Linux 7.3.11**，保持 `cortex-a53` 目标架构（兼容官方 `aarch64_cortex-a53` 软件源）。
- 移植 6.18 的 **新 PPE/EDMA 驱动栈**（`0400/0464/0465` + generic `767/768/775`）：提供 `/sys/kernel/debug/ppe/{active_flows,flows,resource_stats,...}`，`cpuusage` 可显示 PPE 使用率。
- 移植 6.18 的 **bridge flowtable 补丁栈**（`675-01~13`，跳过 MTK 专用 `675-03`）与 `701` 忽略 EOPNOTSUPP 补丁，使 fw4 可同时挂有线/无线设备并下发给 PPE 硬件卸载。
- **QCA8084 SerDes/PCS 链路修复**（`0462/0463`，对齐 6.18），恢复 LAN 口稳定 Link Up。
- **Secure WCSS**（`0520-0526`）与 `ipq9574-be7000.dts` 最小改动，恢复 BE7000 的 2.4G ath11k；BE10000 走独立的三 PCIe QCN9274（WSI）路径，不受影响。
- 7.3 内核模块路径/依赖适配（`raid6_pq`、`polynomial`、`libdes`/`libmd5`/`libarc4`、DMA-BUF 等）。
- BE7000 无线默认脚本（`16_be7000_wireless` / `be7000-wireless-defaults`）：默认 2.4G HE40 + 5G EHT80、区域取 bdata，第三射频默认禁用。
- 诊断与显示：`debuglog` UBI 卷及启动日志采集脚本；`autocore` 修复 arm64 CPU 型号显示（CPU part → Cortex-A73）；`luci-app-router-tool` 补充接口/端口流量/无线设置集成补丁。
- BE10000 设备支持（`ipq9570-be10000.dts`、`ipq-wifi-xiaomi_be10000`、board 脚本、风扇/氛围灯页面）已在分支内，并规划对应测试构建工作流（见下）。

## 三、固件产出与工作流

```mermaid
flowchart LR
    S["每日定时 / 手动"] --> D["每日固件编译 none / openclash / honk / all<br/>（4 个并行工作流）"]
    S --> T7["5-编译7.3测试固件<br/>BE7000 · none + all"]
    S --> T10["6-编译7.3测试固件-BE10000<br/>BE10000 · none + all"]
    D --> R1["每日 Release<br/>vYYYY.MM.DD.NN-每日固件编译-<版本>"]
    T7 --> R2["vYYYY.MM.DD.NN-小米BE7000-7.3测试固件"]
    T10 --> R3["vYYYY.MM.DD.NN-小米BE10000-7.3测试固件"]
```

| 工作流 | 分支 | 触发 / 频率 | 机型 | 版本与发布 |
|---|---|---|---|---|
| 每日固件编译-none / openclash / honk / all | `owrt` | 每日自动 / 手动 | 小米 BE7000、BE10000、AX1800、AX3600-stock | 每个工作流各发 1 个 Release，tag `vYYYY.MM.DD.NN-<版本>`，标题 `vYYYY.MM.DD.NN 每日固件编译-<版本>` |
| 5-编译7.3测试固件 | `owrt-7.3` | 每日自动 / 手动 | 小米 BE7000 | `none` + `all` 两版合并到 1 个 Release，tag `...-be7000-7.3-test`，标题 `vYYYY.MM.DD.NN-小米BE7000-7.3测试固件` |
| 6-编译7.3测试固件-BE10000（新增） | `owrt-7.3` | 每日自动 / 手动 | 小米 BE10000 | `none` + `all` 同 Release，tag `...-be10000-7.3-test`，标题 `vYYYY.MM.DD.NN-小米BE10000-7.3测试固件` |
| 1 - 编译固件 | 触发分支 | 仅手动 | 复选框多选 BE7000 / BE10000 / AX1800 / AX3600，或 `all_devices` 全选 | 自选 `config_file` 与额外软件包；仅 Artifacts（`build-<target>`），不发 Release |
| 2 - 每日四版本编译（手动兜底） | 触发分支 | 仅手动应急 | 四机型 | 旧版合并工作流，作为每日四工作流的手动备份 |
| 2 - 编译单独软件包 | `owrt` + `owrt-ZHrgb-a73` | 仅手动 | a53 / a73 架构 | 输入单个包名，仅 Artifacts |
| 3 - 检查软件包依赖 | `owrt` | 仅手动 | 四机型四选一 | 输入 config + 包名，依赖树写入 Step Summary |

### 各版本功能差异

| 版本 | 额外软件包 |
|---|---|
| `none` | 无（纯 ImmortalWrt 基础固件） |
| `openclash` | `luci-app-openclash` |
| `honk` | `luci-app-honk` |
| `all` | `luci-app-openclash` + `luci-app-honk` + `luci-app-adguardhome`（来自 MinimaxFlora 源，含中文包） |

`5-` / `6-` 的 7.3 测试固件提供 `none` 与 `all` 两档，`all` 包集合与每日 `all` 版一致。

### 工作流内可选参数（对话框 / 输入项）

- **1 - 编译固件**：`config_file` 文本框（默认 `all.config`，可省略 `.config` 后缀）；`be7000` / `be10000` / `ax1800` / `ax3600` 四个布尔复选框（可多选，按 target 自动拆分 job）；`all_devices` 一键全选；`extra_packages` 额外软件包（空格分隔，自动解析依赖）。
- **2 - 编译单独软件包**：`package` 文本框，输入单个包名。
- **3 - 检查软件包依赖**：`config_file` + 四选一机型复选框 + `package`，检查结果写入 Actions 的 Step Summary。
- **5- / 6-编译7.3测试固件**：无参数，Actions 页面点击「Run workflow」即可触发。
- 其它特性：ccache / 工具链 / `dl` 源码缓存、GitHub Release 自动生成（含 SHA256 信息由 GitHub 提供）、PushPlus 结果推送。

### 发布保留策略

- `owrt` 四个每日版本：仅保留最新两轮（4 版本 × 2 轮 = 8 个 Release），旧 Release 与 tag 一并删除；
- `owrt-7.3` 测试固件：BE7000 与 BE10000 各保留最新 1 个 Release，旧的一并删除；
- 其它手动 Release（如 `v1.0.x`、`backup/*`）不受影响。

## 四、固件默认信息（含源码修改位置）

| 项目 | 默认值 |
|---|---|
| 管理地址 | `http://192.168.1.1`（LAN `192.168.1.1/24`，DHCP 服务器开启） |
| 主机名 | `OWRT` |
| 登录用户名 | `root` |
| 初始密码 | **空**（首次登录后请立即在「系统 → 管理权」设置密码） |
| SSH | `ssh root@192.168.1.1`，端口 22 |
| 有线接口 | BE7000：`lan1–lan3` + `wan`；BE10000：`lan1–lan4` + `sfp` + `wan`（WAN 默认 DHCP 客户端） |
| Wi-Fi SSID | 规则 `OWRT-<厂商>-<型号>-<频段>`：BE7000 为 `OWRT-Xiaomi-BE7000-2.4G` / `OWRT-Xiaomi-BE7000-5G`；BE10000 按 2.4G / 5.2G / 5.8G 三频生成（如 `OWRT-Xiaomi-BE10000-2.4G`） |
| Wi-Fi 密码 | `12345678`（`psk2+ccmp`；6GHz 为 `sae+ccmp`） |
| Wi-Fi 默认开关 | 2.4G、5G 默认启用；BE7000 第三射频默认禁用（在「小米控制 → 射频模式」切换并重启） |

### 如何在源码内修改默认值

| 要改的项 | 源码文件（相对仓库根） | 大致位置 | 改法 |
|---|---|---|---|
| LAN IP / 掩码 | `package/base-files/files/bin/config_generate` | 第 246 行 `lan) ipad=${ipaddr:-"192.168.1.1"}`；第 250 行 `netm=${netmask:-"255.255.255.0"}` | 替换引号内的默认 IP / 掩码；只在首次生成配置（首次开机或恢复出厂）时生效 |
| 主机名 | `package/base-files/files/bin/config_generate` | 第 396 行 `set system.@system[-1].hostname='OWRT'` | 改引号内主机名 |
| root 初始密码 | `package/base-files/files/etc/shadow` | 第 1 行 `root:::0:99999:7:::` 的第 2 个字段 | 默认留空 = 空密码；填入密码哈希即可（可用 `openssl passwd -6 '新密码'` 生成） |
| 通用 Wi-Fi 默认 SSID / 加密 / 密码（BE10000 等走 `mac80211.uc` 的机型） | `package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc` | 第 89–104 行 `default_ssid()` 生成规则；第 236 行默认 SSID；第 237 行加密方式（`psk2+ccmp` / `sae+ccmp`）；第 239 行默认密码 `12345678` | 改命名规则或默认值；`12345678` 同时也是 BE7000 的默认密码来源 |
| BE7000 专属 Wi-Fi 默认值 | `target/linux/qualcommbe/ipq95xx/base-files/sbin/be7000-wireless-defaults` | 第 91–100 行：`radio0/radio1` 的 `channel=auto`、`htmode`（HE40 / EHT80）、SSID（第 94 行 `OWRT-Xiaomi-BE7000-2.4G`、第 99 行 `OWRT-Xiaomi-BE7000-5G`）；第 103–108 行第三射频默认 `disabled=1`；第 110–113 行国家码 | 改对应 uci 值；由 `target/linux/qualcommbe/ipq95xx/base-files/etc/uci-defaults/16_be7000_wireless` 第 5–7 行在首次启动调用，仅首次生效（存在 MARKER 后不再覆盖） |
| 默认无线国家码 / 有线接口映射 | `target/linux/qualcommbe/ipq95xx/base-files/etc/board.d/02_network` | 第 80 行 `ucidef_set_country "CN"`（BE7000）；第 22–24 行 BE7000 接口 `lan1 lan2 lan3` + `wan`；第 35–37 行 BE10000 接口 `lan1 lan2 lan3 lan4 sfp` + `wan` | 按需调整；BE7000 无线脚本的 country 另取自 bdata `region`（`be7000-wireless-defaults` 第 51–82 行做映射） |

> 以上均为**编译期默认值**，改完需重新编译固件；已经刷机的设备可直接用 `uci` 或 LuCI 修改，无需重编。

> 提示：CN 监管域下，5G AP 若运行在 DFS 信道（如 ch52–64 / 160MHz），AP 运行期间 LuCI 扫描 5G 会显示无数据；建议将 5G 固定到非 DFS 信道（如 ch48）+ EHT80。7.3 测试固件默认关闭 flow offloading，如需硬件卸载请在「网络 → 防火墙」开启「软件流量分载 + 硬件流量分载」。

## 五、刷机与固件说明

- 产物通常包含 `.bin`（sysupgrade，可在 LuCI 直接升级并保留配置）、`.ubi`（factory / U-Boot 与强制更新用）、`.itb`（initramfs 恢复用）。
- 本仓库的 `.ubi` 镜像不带 sysupgrade 元数据，LuCI 会提示 `Image metadata not present` / `Image check failed`；勾选「强制更新」即可（等价 `sysupgrade -F`）。需要保留原配置时同时勾选「保留配置」。
- 刷机前建议备份原厂及现有配置；7.3 为测试线，如遇问题可刷回 `owrt` 日常固件。

## 六、其它说明

- 默认 APK 源为 `https://mirrors.pku.edu.cn/immortalwrt`，`/etc/apk/repositories.d/distfeeds.list` 为自动生成文件，自定义源请放 `customfeeds.list`。
- 本项目为非官方构建，与小米、OpenWrt、ImmortalWrt 官方无关；固件按现状提供，不附带任何明示或暗示担保，使用风险自负。
- 感谢 `VIKINGYFY/immortalwrt`、OpenWrt、ImmortalWrt 及所有上游开源项目。
