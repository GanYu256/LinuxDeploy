#!/data/adb/magisk/busybox sh
# k20p 无线 ADB 自启动模块
#
# 作用：
#   1. 开机后开启开发者选项与 ADB；
#   2. 设置 adb tcp 端口 5555；
#   3. 确保 Turbo4Pro 上的 Scrcpy for Android 公钥已写入 /data/misc/adb/adb_keys；
#   4. 重启 adbd，并轻量守护 adbd / tcp 端口属性。
#
# 注意：模块只保存公钥（adbkey.pub），不保存任何私钥。
# 私钥由 Turbo4Pro 的 Scrcpy for Android 应用自己保管。

MODDIR=${0%/*}
LOG="$MODDIR/log.log"
export PATH=/system/bin:/system/xbin:/sbin:/su/bin:/debug_ramdisk

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

# 等待 Android 启动完成，settings 服务就绪
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 5
done
sleep 2

# 1) 确保 ADB 公钥存在；保留其他已授权 key，不重复追加
KEY_SRC="$MODDIR/adbkey.pub"
KEY_DST="/data/misc/adb/adb_keys"
if [ -f "$KEY_SRC" ]; then
    mkdir -p /data/misc/adb
    # 只比较 base64 公钥本体，忽略注释，避免因注释变化重复追加
    KEY_ID=$(cat "$KEY_SRC")
    KEY_ID=${KEY_ID%% *}
    if [ -f "$KEY_DST" ]; then
        if ! grep -qF "$KEY_ID" "$KEY_DST" 2>/dev/null; then
            cat "$KEY_SRC" >> "$KEY_DST"
            log "已追加 Turbo4Pro ADB 公钥"
        fi
    else
        cat "$KEY_SRC" > "$KEY_DST"
        log "已写入 Turbo4Pro ADB 公钥"
    fi
    chown 1000:2000 "$KEY_DST" 2>/dev/null
    chmod 640 "$KEY_DST" 2>/dev/null
    chcon u:object_r:adb_keys_file:s0 "$KEY_DST" 2>/dev/null || true
fi

# 2) 开启 ADB，并把端口固定为 5555
settings put global development_settings_enabled 1
settings put global adb_enabled 1
setprop persist.adb.tcp.port 5555
setprop service.adb.tcp.port 5555

# 3) 重启 adbd，让 tcp 端口生效
stop adbd 2>/dev/null
start adbd 2>/dev/null
sleep 2
if pidof adbd >/dev/null 2>&1; then
    log "adbd 已启动（tcp 5555）"
else
    log "adbd 启动失败，将由守护循环重试"
fi

# 4) 轻量守护：adbd 异常退出或 tcp 属性被重置时恢复
while true; do
    sleep 60
    if ! pidof adbd >/dev/null 2>&1; then
        log "adbd 不存在，重新启动"
        settings put global adb_enabled 1 >/dev/null 2>&1
        setprop service.adb.tcp.port 5555
        start adbd >/dev/null 2>&1
    elif [ "$(getprop service.adb.tcp.port)" != "5555" ]; then
        log "tcp 端口属性异常，重置并重启 adbd"
        setprop service.adb.tcp.port 5555
        stop adbd >/dev/null 2>&1
        start adbd >/dev/null 2>&1
    fi
done
