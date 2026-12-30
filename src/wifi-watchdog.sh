#!/bin/bash
# k30p WiFi 断线自愈脚本。
#
# 目标：当前 WiFi 为 Redmi_A630_5G 时，如果 Android 侧掉线，自动触发重连。
# 约束：
#   - 绝不执行 set-wifi-enabled disabled / svc wifi disable；
#   - 只在“完全没连上任何 WiFi”时重连，避免把已经可用的其他 WiFi 切掉；
#   - 密码从 Android 本机保存的 WifiConfigStore.xml 读取，不写死在脚本里；
#   - 支持 --check（只检查）和 --dry-run（只打印动作）。
set -uo pipefail

SSID="${WIFI_SSID:-Redmi_A630_5G}"
SECURITY="${WIFI_SECURITY:-wpa2}"
HOST_ROOT="${HOST_ROOT:-/proc/1/root}"
CHROOT_BIN="${CHROOT_BIN:-/usr/sbin/chroot}"
CONFIG_XML="${WIFI_CONFIG_XML:-$HOST_ROOT/data/misc/apexdata/com.android.wifi/WifiConfigStore.xml}"
STATE_DIR="/run/wifi-watchdog"
LOG_TAG="wifi-watchdog"
MIN_INTERVAL="${WIFI_MIN_INTERVAL:-60}"
CHECK_ONLY=0
DRY_RUN=0

for arg in "$@"; do
    case "$arg" in
        --check) CHECK_ONLY=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            cat <<'USAGE'
用法:
  wifi-watchdog.sh              正常守护（cron 调用）
  wifi-watchdog.sh --check      只检查当前 WiFi 状态
  wifi-watchdog.sh --dry-run    不执行任何重连，只打印将执行的动作
环境变量:
  WIFI_SSID / WIFI_SECURITY     目标 WiFi 和加密类型（默认 Redmi_A630_5G / wpa2）
  WIFI_STATUS_FILE=文件         测试用：从文件读取 cmd wifi status 输出
  WIFI_MIN_INTERVAL=秒          重连最小间隔（默认 60）
USAGE
            exit 0
            ;;
        *) echo "[$LOG_TAG] 未知参数: $arg" >&2; exit 2 ;;
    esac
done

if [[ "$(id -u)" != 0 ]]; then
    echo "[$LOG_TAG] 需要 root" >&2
    exit 1
fi

mkdir -p "$STATE_DIR" 2>/dev/null || true

log() {
    echo "[$(date '+%F %T')] [$LOG_TAG] $*"
}

run_android() {
    "$CHROOT_BIN" "$HOST_ROOT" /system/bin/cmd wifi "$@"
}

read_status() {
    if [[ -n "${WIFI_STATUS_FILE:-}" && -r "$WIFI_STATUS_FILE" ]]; then
        cat "$WIFI_STATUS_FILE"
    else
        run_android status 2>&1
    fi
}

get_psk() {
    [[ -r "$CONFIG_XML" ]] || return 0
    python3 - "$CONFIG_XML" "$SSID" <<'PY' 2>/dev/null
import sys
import xml.etree.ElementTree as ET
path, target = sys.argv[1], sys.argv[2]
try:
    root = ET.parse(path).getroot()
except Exception:
    sys.exit(0)
def field(cfg, name):
    for elem in cfg.findall('string'):
        if elem.get('name') == name:
            return (elem.text or '').strip().strip('"')
    return ''

for net in root.iter('Network'):
    cfg = net.find('WifiConfiguration')
    if cfg is None:
        continue
    if field(cfg, 'SSID') != target:
        continue
    psk = field(cfg, 'PreSharedKey')
    if psk:
        sys.stdout.write(psk)
        break
PY
}

# 防止 cron 重叠执行
exec 9>"$STATE_DIR/lock"
flock -n 9 || exit 0

STATUS="$(read_status)"
CONNECTED="$(printf '%s\n' "$STATUS" | sed -n 's/^Wifi is connected to "\(.*\)".*$/\1/p' | head -1)"

if [[ -n "$CONNECTED" ]]; then
    if (( CHECK_ONLY )); then
        log "已连接 WiFi: $CONNECTED"
    fi
    # 已经连上任何可用 WiFi 就不切换，避免把在线状态人为断开。
    exit 0
fi

if grep -q '^Wifi is disabled' <<<"$STATUS"; then
    if (( CHECK_ONLY )); then
        log "WiFi 当前被禁用（只检查，不执行启用）"
        exit 0
    fi
    if (( DRY_RUN )); then
        log "dry-run: WiFi 被禁用，将执行 set-wifi-enabled enabled（不会禁用）"
        exit 0
    fi
    log "WiFi 被禁用，只执行启用"
    run_android set-wifi-enabled enabled >/dev/null 2>&1 || {
        log "启用 WiFi 失败"
        exit 2
    }
    sleep 10
    STATUS="$(read_status)"
    CONNECTED="$(printf '%s\n' "$STATUS" | sed -n 's/^Wifi is connected to "\(.*\)".*$/\1/p' | head -1)"
    if [[ -n "$CONNECTED" ]]; then
        log "启用后已连接: $CONNECTED"
        exit 0
    fi
fi

if ! grep -q '^Wifi is enabled' <<<"$STATUS"; then
    log "无法识别 WiFi 状态，保守退出"
    exit 2
fi

if (( CHECK_ONLY )); then
    log "WiFi 已启用但未连接"
    exit 1
fi

NOW=$(date +%s)
if [[ -r "$STATE_DIR/last_attempt" ]]; then
    LAST=$(cat "$STATE_DIR/last_attempt" 2>/dev/null || echo 0)
    if (( NOW - LAST < MIN_INTERVAL )); then
        exit 0
    fi
fi

PSK="$(get_psk)"
if [[ -z "$PSK" ]]; then
    log "未从 WifiConfigStore.xml 找到 $SSID 的已保存密码，无法自动重连"
    exit 2
fi

if (( DRY_RUN )); then
    log "dry-run: 将 start-scan 并 connect-network $SSID $SECURITY <redacted>"
    exit 0
fi

echo "$NOW" >"$STATE_DIR/last_attempt"
log "WiFi 未连接，开始重连 $SSID（安全类型 $SECURITY）"

# 仅扫描和连接，不执行 disable。
run_android start-scan >/dev/null 2>&1 || true
sleep 3
if run_android connect-network "$SSID" "$SECURITY" "$PSK" >/dev/null 2>&1; then
    log "已提交 connect-network"
else
    log "connect-network 返回失败"
fi

sleep 8
STATUS="$(read_status)"
CONNECTED="$(printf '%s\n' "$STATUS" | sed -n 's/^Wifi is connected to "\(.*\)".*$/\1/p' | head -1)"
if [[ "$CONNECTED" == "$SSID" ]]; then
    log "重连成功: $CONNECTED"
    exit 0
fi
log "重连后仍未连接（当前: ${CONNECTED:-无}）"
exit 2
