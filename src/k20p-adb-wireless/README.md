# k20p 无线 ADB 自启动模块

给 Redmi K20 Pro（`100.64.1.20`）用的 Magisk 模块：开机自动开启无线 ADB，
监听 `5555`，并确保 Turbo4Pro 上的 `Scrcpy for Android` 公钥已授权。

## 功能

- 开机等待 `sys.boot_completed=1` 后开启开发者选项和 ADB；
- 设置 `persist.adb.tcp.port=5555` / `service.adb.tcp.port=5555`；
- 重启 `adbd`；
- 确保模块内的 `adbkey.pub` 已写入 `/data/misc/adb/adb_keys`（保留其他已授权 key）；
- 每分钟轻量检查 `adbd` 与 tcp 端口属性，异常时自动恢复。

## 密钥

模块只保存 **Turbo4Pro `Scrcpy for Android` 的 ADB 公钥**，不是私钥。

- 来源：Turbo4Pro 应用 `io.github.miuzarte.scrcpyforandroid` 数据中的
  `AdbClient.preferences_pb`；
- 应用内私钥由该 App 自己保管；
- 公钥已转换成 Android ADB 使用的 mincrypt `RSAPublicKey` 格式
  （4 字节 modulus 字数 + n0inv + n + rr + exponent，再 base64）；
- 当前模块中的公钥对应应用 quick devices 里的
  `Redmi K20 Pro → 100.64.1.20:5555`。

## 安装

把本目录放到：

```text
/data/adb/modules/adb_wireless_k20pro/
├── module.prop
├── service.sh
├── adbkey.pub
└── README.md
```

并保证：

```sh
chown -R 0:0 /data/adb/modules/adb_wireless_k20pro
chmod 755 /data/adb/modules/adb_wireless_k20pro/service.sh
chmod 644 /data/adb/modules/adb_wireless_k20pro/module.prop \
          /data/adb/modules/adb_wireless_k20pro/adbkey.pub
```

重启后生效。服务脚本日志在模块目录下的 `log.log`。

## 连接

Turbo4Pro 的 Scrcpy for Android 中已添加：

```text
100.64.1.20:5555
```

k20p 端监听 `adbd` 的 tcp 5555 端口；宿主 Termux sshd 仍在 `8022`，容器
trixie 的 sshd 在 `22`，互不冲突。
