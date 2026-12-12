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
meshctl_detect_wifi_driver() {
    # 优先看加载的模块
    if lsmod 2>/dev/null | grep -q '^ath12k'; then
        echo "ath12k"
    elif lsmod 2>/dev/null | grep -q '^ath11k'; then
        echo "ath11k"
    else
        # fallback: 按 board 推断
        local board=$(meshctl_detect_board)
        case "$board" in
            *be7000*|*be10000*) echo "ath12k" ;;
            *ax3600*|*ax1800*)  echo "ath11k" ;;
            *)                  echo "ath11k" ;;  # 默认保守
        esac
    fi
}

# 检测是否支持 MLO（仅 Wi-Fi7 / ath12k）
meshctl_supports_mlo() {
    [ "$(meshctl_detect_wifi_driver)" = "ath12k" ]
}

# ============ UCI 配置读取（统一接口） ============
# meshctl 配置节：meshctl.cfg
#   role          = cap | re | auto
#   cap_ip        = CAP 的 IP（RE 用）
#   mqtt_host     = MQTT broker 地址
#   mqtt_port     = MQTT 端口（默认 1883，明文；TLS 场景改为 8883）
#   mqtt_user     = MQTT 用户名
#   mqtt_pass     = MQTT 密码
#   mesh_ssid     = mesh 回程 SSID
#   mesh_key      = mesh 回程密码
#   roam_enabled  = 0|1
#   reject_rssi   = 拒绝阈值（dBm，负数）
#   kick_rssi     = 踢除阈值（dBm，负数）
#   hysteresis    = 滞回带（dB，正数）

meshctl_get() {
    uci -q get meshctl.cfg.$1
}

meshctl_role() {
    local role=$(meshctl_get role)
    [ -z "$role" ] && role="auto"
    echo "$role"
}

# auto 模式：有 CAP_IP 且能连上则是 RE，否则是 CAP
meshctl_resolve_role() {
    local role=$(meshctl_role)
    if [ "$role" = "auto" ]; then
        local cap_ip=$(meshctl_get cap_ip)
        if [ -n "$cap_ip" ] && ping -c1 -W2 "$cap_ip" >/dev/null 2>&1; then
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