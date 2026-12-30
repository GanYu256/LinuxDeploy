# k30p WiFi 断线自愈（wifi-watchdog）

## 目的

k30p 当前 WiFi 为 `Redmi_A630_5G`。Android 侧可能自动断开，断开后设备会从 Tailscale/SSH 离线。本脚本由 cron 每分钟检测一次，掉线时触发重新扫描和连接。

## 与容器部署的关系

这不是 Linux Deploy 的部署钩子，也不由部署流程调用。它是 k30p 宿主侧的常驻 WiFi
守护，由 cron 每分钟执行；部署容器期间它同样在运行，因此会顺带降低部署过程中
WiFi 断开的风险，但即使不部署也会持续守护。

## 位置

```text
源文件:   linuxdeploy/src/wifi-watchdog.sh
安装路径: /usr/local/sbin/wifi-watchdog.sh
日志:     /var/log/wifi-watchdog.log
状态:     /run/wifi-watchdog/
cron:     * * * * * /usr/local/sbin/wifi-watchdog.sh >> /var/log/wifi-watchdog.log 2>&1
```

## 安全行为

- **绝不执行** `set-wifi-enabled disabled` 或 `svc wifi disable`；
- 已连接任何 WiFi 时直接退出，不切换网络，避免人为造成掉线；
- WiFi 被禁用时只执行 `set-wifi-enabled enabled`；
- WiFi 启用但没有连接时，执行：
  - `cmd wifi start-scan`
  - `cmd wifi connect-network Redmi_A630_5G wpa2 <系统保存的 PSK>`
- 密码从 Android 本机的 `/data/misc/apexdata/com.android.wifi/WifiConfigStore.xml` 读取，不写入脚本或日志；
- cron 每分钟最多执行一次，脚本带 `flock`，并用 `/run/wifi-watchdog/last_attempt` 限制重连频率（默认 60 秒）。

## 命令

```sh
/usr/local/sbin/wifi-watchdog.sh --check     # 只检查，不执行动作
/usr/local/sbin/wifi-watchdog.sh --dry-run   # 不断开 WiFi，只打印将执行的动作
/usr/local/sbin/wifi-watchdog.sh             # 正常运行（cron 调用）
```

`WIFI_STATUS_FILE=/tmp/status.txt` 可用于离线模拟 `cmd wifi status` 输出，仅测试用。

## 已验证

- 当前连接 `Redmi_A630_5G` 时：`--check` 输出“已连接 WiFi”，退出 0，网络没有变化；
- 模拟 `Wifi is enabled` 但无连接：`--dry-run` 只打印 `start-scan` 和 `connect-network ... <redacted>`；
- 模拟 `Wifi is disabled`：`--dry-run` 只打印 `set-wifi-enabled enabled`，没有禁用动作；
- 日志检查确认密码未出现在输出中。

没有执行实际断开 WiFi 的测试，避免 k30p 当前通过 Tailscale/SSH 失联。

## 依赖

- Android 侧 `cmd wifi`（已确认可用）；
- root 权限；
- Linux Deploy chroot 中的 cron（当前 `/usr/sbin/cron -f` 正在运行）。

如果设备重启，需保证 Linux Deploy 自动启动该 chroot，cron 才会继续执行；当前 crontab 已持久化。
