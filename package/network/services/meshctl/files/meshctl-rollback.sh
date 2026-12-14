#!/bin/sh
# meshctl-rollback - 远程配置推送的崩溃安全回滚（2026-12-14，参考 ZWRT zte-meshd）
# 场景：RE 收到 CAP 下发的回程密钥/信道后，若 45 秒内 peer 未 ESTAB，自动恢复
#       改动前的 wireless/network 配置，避免把自己锁死在失联状态。
# 与 setupd 的 reboot-to-apply 不冲突：本脚本只服务于 agent 的远程配置推送。
# 哨兵与备份放 /etc（持久化），不能用 /var/run（tmpfs，断电即失）。

. /usr/share/meshctl/meshctl-common.sh 2>/dev/null

BAK_DIR=/etc/meshctl-backup
PENDING=$BAK_DIR/pending
CONFIRM_SEC=45

# 改动前备份 + 写哨兵；由 agent 在应用 CAP 配置前调用
meshctl_rollback_begin() {
    mkdir -p "$BAK_DIR"
    cp /etc/config/wireless "$BAK_DIR/wireless" 2>/dev/null
    cp /etc/config/network  "$BAK_DIR/network"  2>/dev/null
    echo "$(date +%s)" > "$PENDING"
    logger -t meshctl "rollback: backup saved, pending armed"
}

# 配置已确认可用（peer ESTAB）——清哨兵
meshctl_rollback_ack() {
    rm -f "$PENDING"
    logger -t meshctl "rollback: config acked, pending cleared"
}

# 恢复备份并 reload；返回 0 表示执行了回滚
meshctl_rollback_restore() {
    [ -f "$PENDING" ] || return 1
    local ts=$(cat "$PENDING" 2>/dev/null)
    local now=$(date +%s)
    # 未到确认窗口不动（避免误回滚）
    [ -n "$ts" ] && [ $((now - ts)) -lt "$CONFIRM_SEC" ] && return 1

    logger -t meshctl "rollback: restoring /etc/config from backup (pending age=$((now - ts))s)"
    [ -f "$BAK_DIR/wireless" ] && cp "$BAK_DIR/wireless" /etc/config/wireless
    [ -f "$BAK_DIR/network" ]  && cp "$BAK_DIR/network"  /etc/config/network
    rm -f "$PENDING"
    wifi reload >/dev/null 2>&1 &
    ifup lan >/dev/null 2>&1 &
    return 0
}

# 启动自检：发现残留哨兵（上次改动未确认，含断电场景）即回滚
meshctl_rollback_recover() {
    [ -f "$PENDING" ] || return 0
    logger -t meshctl "rollback: found stale pending at boot, recovering"
    [ -f "$BAK_DIR/wireless" ] && cp "$BAK_DIR/wireless" /etc/config/wireless
    [ -f "$BAK_DIR/network" ]  && cp "$BAK_DIR/network"  /etc/config/network
    rm -f "$PENDING"
    return 0
}

# 后台确认器：起一个子进程，CONFIRM_SEC 后检查 peer 是否 ESTAB，
# 未 ESTAB 则回滚。由 agent 在 apply_config 成功后调用。
meshctl_rollback_watch() {
    # 2026-12-14 修复：备份必须由调用方在【改动 uci 之前】用 begin 完成。
    # 这里绝不能重新 begin/rm PENDING —— 那样备份的是已 commit 的新配置，
    # 回滚就失去意义。没有 pending 说明不是受控推送，直接跳过。
    [ -f "$PENDING" ] || { logger -t meshctl "rollback: no pending backup, skip watch"; return 0; }
    (
        sleep "$CONFIRM_SEC"
        [ -f "$PENDING" ] || exit 0        # 已被 ack 清掉
        est=0
        for m in $(iw dev 2>/dev/null | awk '/Interface/{n=$2} /type mesh point/{print n}'); do
            iw dev "$m" station dump 2>/dev/null | grep -q 'mesh plink:.*ESTAB' && est=1 && break
        done
        # WDS 模式无 mesh point，改用 carrier/operstate 判断回程是否 up
        if [ "$est" = "0" ] && [ "$(meshctl_backhaul_proto)" = "wds" ]; then
            # 2026-12-14 修复：不能看 operstate —— 业务 AP 接口恒 up，
            # WDS 失联也会被误判成功。只有 sta 关联成功时
            # `iw dev <iface> link` 才输出 "Connected to ..."。
            for m in $(iw dev 2>/dev/null | awk '/Interface/{n=$2} /type managed/{print n}'); do
                iw dev "$m" link 2>/dev/null | grep -q '^Connected to ' && est=1 && break
            done
        fi
        if [ "$est" = "0" ]; then
            logger -t meshctl "rollback: peer not ESTAB after ${CONFIRM_SEC}s, reverting"
            meshctl_rollback_restore
        else
            meshctl_rollback_ack
        fi
    ) &
}

case "$1" in
    begin)   meshctl_rollback_begin ;;
    ack)     meshctl_rollback_ack ;;
    watch)   meshctl_rollback_watch ;;
    restore) meshctl_rollback_restore ;;
    recover) meshctl_rollback_recover ;;
    *)       echo "usage: $0 {begin|ack|watch|restore|recover}" ;;
esac
