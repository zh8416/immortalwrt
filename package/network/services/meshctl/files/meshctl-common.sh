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
    local radio ch mesh_radio="" first_5g="" drv

    # ath11k(AX1800/AX3600) 建不了 mesh（实测 RTNETLINK Not supported），跳过
    drv=$(meshctl_detect_wifi_driver)
    [ "$drv" = "ath11k" ] && return 0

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
        if [ -n "$key" ] && [ "$(meshctl_get cap_ip)" = "192.168.1.1" ]; then
            # cap_ip 已指向上级、且本地已有 key（首启或已从 CAP 领过）：直接启用，
            # 不必等下一次 MQTT 广播，缩短新设备入网时间。
            uci -q set wireless.mesh_bh.disabled="0"
        else
            uci -q set wireless.mesh_bh.disabled="1"
        fi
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