# Linux Deploy

在 Android 上部署 Linux 发行版（chroot）。

## 项目结构

```
src/
├── linuxdeploy-cli/    # 命令行核心（POSIX sh，Android 上经 su 调用）
└── linuxdeploy-pro/    # Android 前端 App（Kotlin + Jetpack Compose）
```

- **linuxdeploy-cli**：部署/启动/停止/配置管理 CLI。支持 Debian/Ubuntu/Kali/Archlinux/Fedora/Alpine等发行版
- **linuxdeploy-pro**：Android App（minSdk 28 / targetSdk 36），内置最新 CLI 资源（`app/src/main/assets/linuxdeploy-cli/`），首次启动自动解压；支持配置管理、部署、启动/停止、容器内终端、开机自启。

## 版本

当前版本：**4.1.24**（CLI `VERSION` 与 App `versionCode 40124 / versionName 4.1.24` 保持一致；App 内置 CLI 资源的 `EXTRACT_MARKER` 同步为 4.1.24，版本变化时自动重新解压）。

## 构建

### CLI

`cli.sh` 为单文件入口，依赖 `include/` 组件目录，无编译步骤；在 Android 上由 App 解压至应用私有目录后经 `su -c` 调用。

### Android App

```bash
cd src/linuxdeploy-pro
./gradlew assembleRelease   # 产出 app/build/outputs/apk/release/app-release.apk
```

签名密钥（`keystore/linuxdeploy-pro.jks`）不入库，构建前需自行放置。

## 许可

GPLv3。CLI 沿袭自 [linuxdeploy](https://github.com/meefik/linuxdeploy) 的 GPLv3 代码进行重构，App 前端为独立实现。

## WiFi 断线自愈

- 脚本：[src/wifi-watchdog.sh](src/wifi-watchdog.sh)
- 说明：[docs/wifi-watchdog.md](docs/wifi-watchdog.md)
- 安装后由 root cron 每分钟执行，断开时自动重连 `Redmi_A630_5G`。
- 这是 k30p 宿主侧的常驻 WiFi 守护，不依赖容器部署流程；部署期间同样在运行。

## k20p 无线 ADB 模块

- 模块源码：[src/k20p-adb-wireless/](src/k20p-adb-wireless/)
- 功能：k20p 开机自动启动 `adbd` tcp 5555，并把 Turbo4Pro
  `Scrcpy for Android` 的 ADB 公钥写入 `/data/misc/adb/adb_keys`。
- 说明：[src/k20p-adb-wireless/README.md](src/k20p-adb-wireless/README.md)
