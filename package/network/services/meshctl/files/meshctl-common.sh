#!/bin/sh
# meshctl-common.sh - 四机型通用配置库
# 适用：BE7000/BE10000 (ath12k/Wi-Fi7) + AX3600/AX1800 (ath11k/Wi-Fi6)
# 设计原则：运行时自适应，按 board_name/驱动类型分支，代码通用

# ============ 设备检测（运行时自适应） ============
meshctl_detect_board() {
    . /etc/openwrt_release 2>/dev/null
    BOARD_NAME="$( . /lib/functions.sh; board_name 2>/dev/null )"
    [ -z "$BOARD_NAME" ] && BOARD_NAME="$( grep -oE 'xiaomi,[a-z0-9]+' /tmp/sysinfo/board_name 2>/dev/null | head -1 )"
    echo "$BOARD_NAME"
}

# 检测 WiFi 驱动代际：ath12k (Wi-Fi7) 或 ath11k (Wi-Fi6)
# 不能只看 lsmod：all.config 全量编译时 kmod-ath12k 也会被装进 ath11k 机型，
# AX1800 实测 lsmod 里 ath12k 与 ath11k 同时存在，但 ath12k 没绑定任何 phy。
# 唯一可靠依据是 /sys/class/ieee80211/*/device/driver 指向的真实模块。
meshctl_detect_wifi_driver() {
    local p d saw_ath11k=0
    # 注意：/sys/class/ieee80211 下的目录名随 wifi-scripts 版本而异
    # （upstream 叫 phy0/phy1，immortalwrt 这套直接叫 wl0/wl1），
    # 所以必须用通配 * 而不是 phy*，否则永远匹配不到、白白退到板型推断。
    #
    # 关键（2026-12-12 实机）：BE7000 同时有 ath11k(wl0, 2.4G) 和 ath12k(wl1, 5G)，
    # 若遇到第一个 ath11k 就 return，会把 Wi-Fi7 机型误判为 ath11k，进而
    # meshctl_ensure_mesh_iface 直接跳过、mesh 建不起来。必须两遍扫描：
    # 先找 ath12k，确认没有再认 ath11k。
    for p in /sys/class/ieee80211/* /sys/class/net/wl*; do
        [ -e "$p" ] || continue
        d=$(basename "$(readlink -f "$p/device/driver" 2>/dev/null)" 2>/dev/null)
        case "$d" in
            ath12k*) echo "ath12k"; return 0 ;;
            ath11k*) saw_ath11k=1 ;;
        esac
    done
    [ "$saw_ath11k" = "1" ] && { echo "ath11k"; return 0; }
    # fallback 1：按板型推断（仍比 lsmod 可靠）
    local board=$(meshctl_detect_board)
    case "$board" in
        *be7000*|*be10000*) echo "ath12k"; return 0 ;;
        *ax3600*|*ax1800*)  echo "ath11k"; return 0 ;;
    esac
    # fallback 2：最后才退回 lsmod
    if lsmod 2>/dev/null | grep -q ' ath12k '; then
        echo "ath12k"
    else
        echo "ath11k"
    fi
}

# 检测是否支持 MLO（仅 Wi-Fi7 / ath12k）
meshctl_supports_mlo() {
    [ "$(meshctl_detect_wifi_driver)" = "ath12k" ]
}

# 检测 ath11k/ath12k 的 frame_mode 模块参数（2026-12-14，参考 ZWRT zte-meshd）
# frame_mode=0 表示驱动支持 802.11s；非0或参数不存在则优先 4addr WDS。
# 该参数依赖内核 patch，upstream 默认没有；读不到按 1（保守走 WDS）处理。
meshctl_detect_frame_mode() {
    local m f v
    for m in ath11k ath12k; do
        f="/sys/module/$m/parameters/frame_mode"
        [ -r "$f" ] || continue
        v=$(cat "$f" 2>/dev/null | tr -d ' \n')
        [ -n "$v" ] && { echo "$v"; return 0; }
    done
    echo "1"
}

# 回程协议决策：80211s | wds
# - UCI backhaul_proto 显式指定（80211s/wds）优先，作为现场逃生舱
# - auto: ath12k(BE10000/BE7000) 固定 80211s —— 已实测 ESTAB + 0 丢包，绝不回归；
#         ath11k(AX1800/AX3600) 按 frame_mode：0->80211s，否则 ->4addr WDS
meshctl_backhaul_proto() {
    local p=$(meshctl_get backhaul_proto)
    case "$p" in
        80211s|wds) echo "$p"; return 0 ;;
    esac
    local drv=$(meshctl_detect_wifi_driver)
    [ "$drv" = "ath12k" ] && { echo "80211s"; return 0; }
    local fm=$(meshctl_detect_frame_mode)
    [ "$fm" = "0" ] && echo "80211s" || echo "wds"
}

# ============ UCI 配置读取（统一接口） ============
# meshctl 配置节：meshctl.cfg
#   role              = cap | re | auto
#   cap_ip            = CAP 的 IP（RE 用）
#   node_id           = 节点标识（空则自动取 MAC 后 6 位）
#   configured        = 0 未配网 / 1 已配好（决定是否开配网窗口）
#   auto_role         = 1 允许 auto 自动升主 / 0 必须手动指定
#   mqtt_host         = MQTT broker 地址（空则用 cap_ip / 127.0.0.1）
#   mqtt_port         = MQTT 端口（默认 1883 明文；TLS 场景改 8883）
#   mqtt_user/pass    = MQTT 账号
#   backhaul_band     = 回程频段，固定 5g（大陆无 6GHz）
#   backhaul_width    = 80 | 160（160 需 DFS，默认 80 更稳）
#   bh_ssid           = 回程 SSID（空则自动 owrt-mesh-bh-<后6位>）
#   bh_key            = 回程密钥（空则首次自动生成 32 位随机串）
#   wired_priority    = 有线在位时关闭无线回程
#   setup_enabled     = 是否允许配网窗口
#   setup_window      = 配网窗口时长（秒，默认 600）
#   setup_ssid_prefix = 配网 AP 前缀
#   roam_enabled      = 0|1
#   reject_rssi       = 拒绝阈值（dBm，负数）
#   kick_rssi         = 踢除阈值（dBm，负数）
#   hysteresis        = 滞回带（dB，正数）
#   heartbeat_timeout = 无心跳剔除秒数
#   topo_sync_interval= 拓扑刷新间隔（秒）

meshctl_get() {
    uci -q get meshctl.cfg.$1
}

meshctl_role() {
    local role=$(meshctl_get role)
    [ -z "$role" ] && role="auto"
    echo "$role"
}

# ============ 节点身份（懒生成，避免同型号多台撞 ID） ============
# 原实现用 board_name 拼 ID，两台同型号会得到同一个 re-xiaomi-be7000
# 这里改成 MAC 后 6 位，首次调用时生成并写回 uci
meshctl_gen_suffix() {
    local iface mac=""
    for iface in br-lan eth0 eth1; do
        if [ -r "/sys/class/net/$iface/address" ]; then
            mac=$(cat "/sys/class/net/$iface/address")
            break
        fi
    done
    [ -z "$mac" ] && return 1
    echo "$mac" | tr -d ':' | cut -c7-12
}

meshctl_node_id() {
    local id=$(meshctl_get node_id)
    if [ -z "$id" ]; then
        id=$(meshctl_gen_suffix)
        if [ -n "$id" ]; then
            uci -q set meshctl.cfg.node_id="$id"
            uci -q commit meshctl
        fi
    fi
    echo "$id"
}

meshctl_backhaul_ssid() {
    local s=$(meshctl_get bh_ssid)
    if [ -z "$s" ]; then
        local id=$(meshctl_node_id)
        [ -z "$id" ] && return 1
        s="owrt-mesh-bh-$id"
        uci -q set meshctl.cfg.bh_ssid="$s"
        uci -q commit meshctl
    fi
    echo "$s"
}

meshctl_backhaul_key() {
    local k=$(meshctl_get bh_key)
    if [ -z "$k" ]; then
        k=$(dd if=/dev/urandom bs=16 count=1 2>/dev/null | md5sum 2>/dev/null | cut -c1-32)
        [ -z "$k" ] && return 1
        uci -q set meshctl.cfg.bh_key="$k"
        uci -q commit meshctl
    fi
    echo "$k"
}

# ============ 运行时补建 mesh 接口 ============
# 背景（2026-12-12 实机踩坑）：uci-defaults 在 rcS 早期执行，那时
# /etc/config/wireless 还没生成，`uci show wireless` 为空，导致 mesh section
# 创建分支被整体跳过。表现：全新 sysupgrade -n 后三台都没有 mesh 接口，
# agent 收到 CAP 下发的密钥也只改不建（wireless.mesh_bh 不存在 -> apply_config
# 里的 `uci set wireless.mesh_bh.key` 静默失败），无线回程彻底建不起来。
#
# 本函数在 agent/server 启动后调用（此时 wireless 已由 wifi-scripts 生成），
# 负责把缺失的 mesh section 补齐。幂等：section 已存在时只校正，不重建。
# 参数：$1 = cap | re（决定 network 成员与 disabled 策略）
meshctl_ensure_mesh_iface() {
    local role="$1"
    local radio ch mesh_radio="" first_5g="" drv proto

    # 2026-12-14: 旧代码一句 `ath11k && return 0` 把 AX1800 排除在无线回程之外。
    # 现按回程协议分流：ath11k 默认走 4addr WDS（ztemeshd 思路），frame_mode=0
    # 的机型仍可走 80211s；ath12k(BE 系列) 保持 80211s 不动。
    drv=$(meshctl_detect_wifi_driver)
    proto=$(meshctl_backhaul_proto)
    meshctl_log "ensure_mesh: role=$role drv=$drv proto=$proto"

    # 2026-12-14 修复：CAP 必须按【对端】能力提供回程，而不是只看自己。
    # BE10000(CAP, ath12k) 自己走 80211s，但 AX1800(RE, ath11k) 只能走 4addr WDS。
    # 所以 wds_backhaul=1 时 CAP 要同时提供 80211s mesh + 隐藏 WDS AP。
    # 两者分处不同 radio（BE10000 双 5G：业务/WDS 在 radio0，mesh 在空闲 radio1）。
    if [ "$role" = "cap" ] && [ "$proto" != "wds" ] && [ "$(meshctl_get wds_backhaul)" = "1" ]; then
        meshctl_ensure_wds_iface "cap" >/dev/null 2>&1
    fi

    if [ "$proto" = "wds" ]; then
        meshctl_ensure_wds_iface "$role"
        return $?
    fi

    # 选 5g radio：优先选没有 AP 的 radio（避免同 radio AP+mesh 冲突）
    # BE10000 有 radio0/radio1 两个 5G，radio0 跑 AP，radio1 应该跑 mesh
    # ath12k 驱动不支持同 radio 上 AP+mesh point 共存，会报 mesh join error=-16
    local has_ap=0
    for radio in $(uci show wireless 2>/dev/null | sed -n "s/^wireless\.\([a-z0-9_]*\)=wifi-device$/\1/p"); do
        [ "$(uci -q get wireless.$radio.band)" = "5g" ] || continue
        [ -z "$first_5g" ] && first_5g="$radio"
        # 检查这个 radio 是否已经有【启用的】AP 接口。
        # disabled 的 AP 不算——双 5G 机型 create 时会禁用第二个 AP 把它留给 mesh。
        has_ap=0
        for sec in $(uci show wireless 2>/dev/null | sed -n "s/^wireless\.\([a-z0-9_]*\)=wifi-iface$/\1/p"); do
            [ "$(uci -q get wireless.$sec.device)" = "$radio" ] || continue
            [ "$(uci -q get wireless.$sec.mode)" = "ap" ] || continue
            [ "$(uci -q get wireless.$sec.disabled)" = "1" ] && continue
            has_ap=1; break
        done
        # 如果没有启用的 AP，优先选这个 radio 作为 mesh radio
        [ "$has_ap" = "0" ] && { mesh_radio="$radio"; break; }
        ch=$(uci -q get wireless.$radio.channel)
        case "$ch" in
            149|153|157|161|165|169|173|177) [ -z "$mesh_radio" ] && mesh_radio="$radio" ;;
        esac
    done
    [ -z "$mesh_radio" ] && mesh_radio="$first_5g"
    [ -z "$mesh_radio" ] && {
        meshctl_log "ensure_mesh: no 5g radio found, skip"
        return 1
    }

    # 固定回程信道：优先非 DFS 信道（149-165），避免每次都要等 60 秒 CAC 雷达检测
    # CAP 和 RE 必须用同一信道，否则 802.11s 物理上组不了网
    local mesh_ch=$(uci -q get meshctl.cfg.backhaul_channel)
    [ -z "$mesh_ch" ] && mesh_ch="149"  # 默认非 DFS 信道
    if [ "$(uci -q get wireless.$mesh_radio.channel)" != "$mesh_ch" ]; then
        uci -q set wireless.$mesh_radio.channel="$mesh_ch"
    fi
    # 同步带宽：RE 必须和 CAP 用同样的 htmode，否则 mesh 组不起来
    local mesh_htmode=$(uci -q get meshctl.cfg.backhaul_htmode)
    [ -z "$mesh_htmode" ] && mesh_htmode="EHT80"  # 默认 80MHz，比 160MHz 稳定
    if [ "$(uci -q get wireless.$mesh_radio.htmode)" != "$mesh_htmode" ]; then
        uci -q set wireless.$mesh_radio.htmode="$mesh_htmode"
    fi

    if [ -z "$(uci -q get wireless.mesh_bh)" ]; then
        uci -q set wireless.mesh_bh=wifi-iface
        uci -q set wireless.mesh_bh.mode="mesh"
        uci -q set wireless.mesh_bh.mesh_fwding="0"
        meshctl_log "ensure_mesh: created wireless.mesh_bh on $mesh_radio role=$role"
    fi
    # 关键（2026-12-13 实机）：mesh_bh 由 uci-defaults 首启建立，那时两个 5G
    # radio 都还是 AP，可能绑在了有 AP 的 radio0 上（ath12k 报 join error=-16）。
    # create 收尾禁用第二个 5G AP 后必须把 mesh 迁到这个空闲 radio——所以这里
    # 无论 mesh_bh 是否已存在，都强制刷新 device 为选出的无 AP radio。
    uci -q set wireless.mesh_bh.device="$mesh_radio"

    local key=$(meshctl_backhaul_key)
    local ssid=$(meshctl_backhaul_ssid)
    uci -q set wireless.mesh_bh.mesh_id="owrt-mesh-bh"
    uci -q set wireless.mesh_bh.encryption="sae"
    [ -n "$key" ]  && uci -q set wireless.mesh_bh.key="$key"
    [ -n "$ssid" ] && uci -q set wireless.mesh_bh.mesh_id="$ssid"

    if [ "$role" = "cap" ]; then
        # CAP 是根节点，没有 uplinkd 帮它加桥，必须设 network=lan 并立即启用
        uci -q set wireless.mesh_bh.network="lan"
        uci -q set wireless.mesh_bh.disabled="0"
    else
        # RE 绝不设 network：桥成员交给 uplinkd 按有线状态切换，防成环。
        # RE 的 key 由 CAP 通过 MQTT 下发，这里先保持 disabled，等 apply_config
        # 收到密钥并写入后再启用（key_changed -> wifi reload）。
        uci -q delete wireless.mesh_bh.network
        # 2026-12-15 修复：原判断写死 cap_ip=192.168.1.1，用户 CAP 可为 10./172./
        # 任意网段，导致 reboot 后 mesh 被禁用、只能等 MQTT 广播异步启用（时序不稳）。
        # 改为 cap_ip 非空即启用——配网成功必然已回填 cap_ip，等价于"已指向上级"，
        # 与 CAP 立即启用对称，且不依赖任何固定 IP。
        if [ -n "$key" ] && [ -n "$(meshctl_get cap_ip)" ]; then
            uci -q set wireless.mesh_bh.disabled="0"
        else
            uci -q set wireless.mesh_bh.disabled="1"
        fi
    fi
    uci commit wireless
    return 0
}

# 建 4-addr WDS 回程接口（ath11k / AX1800/AX3600）
# 2026-12-14 参考 ZWRT zte-meshd 的 oem_direct_pair：
#   RE: mode=sta + wds=1，复用 mesh_bh section（apply_config 下发的 key 直接生效）
#   CAP: mode=ap + wds=1 + hidden=1，独立 wds_bh_ap section（默认关闭，UCI 开启）
# 两端共用 bh_ssid/bh_key（和 80211s 同源，CAP 经 MQTT 下发），不新增字段。
# 桥接：WDS 接口由 netifd 按 network=lan 自动加桥；uplinkd 只识别 mesh point，
# 对 WDS 不生效 —— 因此 WDS 用于纯无线回程场景（无有线接上游），不成环。
meshctl_ensure_wds_iface() {
    local role="$1"
    local radio ch mesh_radio="" first_5g="" sec
    local key=$(meshctl_backhaul_key)
    local ssid=$(meshctl_backhaul_ssid)

    # 选 5G radio：优先无启用 AP 的 radio；CAP 的 WDS AP 改用第一个 5G（与业务 AP 共存）
    for radio in $(uci show wireless 2>/dev/null | sed -n "s/^wireless\.\([a-z0-9_]*\)=wifi-device$/\1/p"); do
        [ "$(uci -q get wireless.$radio.band)" = "5g" ] || continue
        [ -z "$first_5g" ] && first_5g="$radio"
        local has_ap=0
        for sec in $(uci show wireless 2>/dev/null | sed -n "s/^wireless\.\([a-z0-9_]*\)=wifi-iface$/\1/p"); do
            [ "$(uci -q get wireless.$sec.device)" = "$radio" ] || continue
            [ "$(uci -q get wireless.$sec.mode)" = "ap" ] || continue
            [ "$(uci -q get wireless.$sec.disabled)" = "1" ] && continue
            has_ap=1; break
        done
        [ "$has_ap" = "0" ] && { mesh_radio="$radio"; break; }
    done
    [ -z "$mesh_radio" ] && mesh_radio="$first_5g"
    [ -z "$mesh_radio" ] && { meshctl_log "ensure_wds: no 5g radio"; return 1; }

    # 复用 80211s 的信道/带宽配置字段，两端必须一致
    local wds_ch=$(uci -q get meshctl.cfg.backhaul_channel)
    [ -z "$wds_ch" ] && wds_ch="149"
    uci -q set wireless.$mesh_radio.channel="$wds_ch"
    local wds_ht=$(uci -q get meshctl.cfg.backhaul_htmode)
    [ -z "$wds_ht" ] && wds_ht="EHT80"
    # ath11k 无 EHT，按驱动降级到 HE80
    if [ "$(meshctl_detect_wifi_driver)" = "ath11k" ]; then
        case "$wds_ht" in
            EHT*) wds_ht="HE80" ;;
        esac
    fi
    uci -q set wireless.$mesh_radio.htmode="$wds_ht"

    if [ "$role" = "cap" ]; then
        # CAP 默认不建 WDS AP（不影响 BE 现有 80211s 组网）；
        # 要接 AX1800 时：`uci set meshctl.cfg.wds_backhaul=1 && uci commit`
        [ "$(meshctl_get wds_backhaul)" = "1" ] || {
            meshctl_log "ensure_wds: cap wds_backhaul disabled, skip"
            return 0
        }
        uci -q delete wireless.wds_bh_ap
        uci -q set wireless.wds_bh_ap=wifi-iface
        # 2026-12-14 修复：WDS AP 必须落在上面已设好 channel/htmode 的 mesh_radio，
        # 否则双 5G 机型 first_5g != mesh_radio，AP 跑业务信道、RE sta 跑 149 对不上。
        # 仅当 CAP 自己走 80211s（ath12k 混组场景）时才退回 first_5g，避免与
        # 同 radio 的 80211s mesh 冲突（ath12k 不支持 AP+mesh 共存）。
        local wds_ap_dev="$mesh_radio"
        [ "$(meshctl_backhaul_proto)" != "wds" ] && wds_ap_dev="$first_5g"
        uci -q set wireless.wds_bh_ap.device="$wds_ap_dev"
        uci -q set wireless.wds_bh_ap.mode="ap"
        uci -q set wireless.wds_bh_ap.wds="1"
        uci -q set wireless.wds_bh_ap.hidden="1"
        uci -q set wireless.wds_bh_ap.ssid="$ssid"
        uci -q set wireless.wds_bh_ap.encryption="psk2+ccmp"
        [ -n "$key" ] && uci -q set wireless.wds_bh_ap.key="$key"
        uci -q set wireless.wds_bh_ap.network="lan"
        uci -q set wireless.wds_bh_ap.disabled="0"
        meshctl_log "ensure_wds: cap backhaul AP on $wds_ap_dev ssid=$ssid"
    else
        # RE：复用 mesh_bh section 建 4addr station，清掉 80211s 专属字段
        if [ -z "$(uci -q get wireless.mesh_bh)" ]; then
            uci -q set wireless.mesh_bh=wifi-iface
        fi
        uci -q delete wireless.mesh_bh.mesh_id
        uci -q delete wireless.mesh_bh.mesh_fwding
        uci -q set wireless.mesh_bh.device="$mesh_radio"
        uci -q set wireless.mesh_bh.mode="sta"
        uci -q set wireless.mesh_bh.wds="1"
        uci -q set wireless.mesh_bh.ssid="$ssid"
        uci -q set wireless.mesh_bh.encryption="psk2+ccmp"
        [ -n "$key" ] && uci -q set wireless.mesh_bh.key="$key"
        # WDS 由 netifd 加桥：纯无线回程场景下安全；不交给 uplinkd（它只认 mesh point）
        uci -q set wireless.mesh_bh.network="lan"
        if [ -n "$key" ] && [ -n "$(meshctl_get cap_ip)" ]; then
            uci -q set wireless.mesh_bh.disabled="0"
        else
            uci -q set wireless.mesh_bh.disabled="1"
        fi
        meshctl_log "ensure_wds: re station on $mesh_radio ssid=$ssid"
    fi
    uci commit wireless
    return 0
}

meshctl_is_configured() {
    [ "$(meshctl_get configured)" = "1" ]
}

meshctl_mark_configured() {
    uci -q set meshctl.cfg.configured='1'
    uci -q commit meshctl
}

meshctl_reset_configured() {
    uci -q set meshctl.cfg.configured='0'
    uci -q commit meshctl
}

# auto 模式判定
#   cap_ip 有值   -> re（明确指定了上级，即便 CAP 暂时没起来也不升主，
#                    否则开机顺序一错两台都成 CAP，两个 broker 抢 1883）
#   cap_ip 为空   -> auto_role=1 升 cap（首台），auto_role=0 保持 re 待配网
meshctl_resolve_role() {
    local role=$(meshctl_role)
    if [ "$role" = "auto" ]; then
        local cap_ip=$(meshctl_get cap_ip)
        if [ -n "$cap_ip" ]; then
            echo "re"
        elif [ "$(meshctl_get auto_role)" = "0" ]; then
            echo "re"
        else
            echo "cap"
        fi
    else
        echo "$role"
    fi
}

# ============ 漫游阈值（双阈值 + 滞回，参考小米 roam.conf） ============
# 小米参考值（/tmp/roam.conf）：
#   APSteeringThreshold_SETTING_W2G=-70, W5G=-65, W5G2=-70
#   APSteerToPeerMinRSSIIncThreshold=8  (滞回)
#   DownlinkTargetRSSIThreshold_W2=-55, W5=-60
meshctl_roam_thresholds() {
    local reject_rssi=$(meshctl_get reject_rssi)
    local kick_rssi=$(meshctl_get kick_rssi)
    local hysteresis=$(meshctl_get hysteresis)
    # 默认值参考小米
    [ -z "$reject_rssi" ] && reject_rssi="-70"
    [ -z "$kick_rssi" ]   && kick_rssi="-65"
    [ -z "$hysteresis" ]  && hysteresis="8"
    echo "$reject_rssi $kick_rssi $hysteresis"
}

# ============ 日志 ============
meshctl_log() {
    logger -t meshctl "$@"
}

# 判断某个命令行模式是否还在跑（看门狗用）
# busybox 的 pgrep 不支持 -f，ps 的输出又会按屏幕宽度截断（实测截在
# "meshctl/cap/" 处，pattern 里的 config 永远匹配不到），所以直接读
# /proc/*/cmdline 拿完整命令行再正则匹配
meshctl_proc_alive() {
    local pattern="$1"
    [ -z "$pattern" ] && return 1
    local p
    for p in /proc/[0-9]*; do
        [ -r "$p/cmdline" ] || continue
        if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -qE "$pattern"; then
            return 0
        fi
    done
    return 1
}

# ============ 状态文件（参考小米 /var/run/topomon/） ============
MESHCTL_STATE_DIR="/var/run/meshctl"
meshctl_state_init() {
    mkdir -p "$MESHCTL_STATE_DIR"
}
meshctl_set_state() {
    echo "$2" > "$MESHCTL_STATE_DIR/$1"
}
meshctl_get_state() {
    cat "$MESHCTL_STATE_DIR/$1" 2>/dev/null
}