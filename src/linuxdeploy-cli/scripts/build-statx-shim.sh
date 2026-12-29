#!/bin/bash
################################################################################
# 生成内置 statx 兼容层（statx_shim_arm64.so）
#
# 背景：部分 Android 宿主（如 k20pro）没有 gcc，也装不了 glibc 工具链，
# 不能在部署时现场编译 statx_shim.c。CLI 改为随包内置 arm64 预编译产物，
# 宿主无 gcc 也能为旧内核容器补齐 STATX_MNT_ID。
#
# 兼容性要求：产物只允许依赖 GLIBC_2.17（aarch64 glibc 基线），
# 这样 Debian/Ubuntu/Kali 等新旧 glibc 容器都能 LD_PRELOAD。
#
# 用法：scripts/build-statx-shim.sh
################################################################################
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="statx_shim_arm64.so"
SRC="statx_shim.c"

if [ "$(uname -m)" != "aarch64" ]; then
    echo "!! 只能在 aarch64 宿主上构建内置兼容层（当前：$(uname -m)）" >&2
    exit 1
fi
if ! command -v gcc >/dev/null 2>&1; then
    echo "!! 当前宿主没有 gcc，无法生成内置兼容层" >&2
    exit 1
fi
[ -f "${SRC}" ] || { echo "!! 找不到源码：${SRC}" >&2; exit 1; }

TMP_OUT="${OUT}.tmp"
trap 'rm -f "${TMP_OUT}"' EXIT

echo "==> 编译 ${SRC} → ${OUT}"
gcc -shared -fPIC -O2 -Wall -Wextra \
    -ffunction-sections -fdata-sections -Wl,--gc-sections -s \
    -o "${TMP_OUT}" "${SRC}"

# 架构校验
if ! readelf -h "${TMP_OUT}" | grep -q 'AArch64'; then
    echo "!! 产物不是 AArch64 ELF" >&2
    exit 1
fi

# 符号版本校验：高于 GLIBC_2.17 的依赖会让旧容器加载失败
VERS=$(readelf -V "${TMP_OUT}" 2>/dev/null \
    | grep -o 'GLIBC_[0-9][0-9.]*' | sort -u || true)
echo "==> glibc 符号版本：${VERS:-无}"
if [ -n "${VERS}" ] && [ "${VERS}" != "GLIBC_2.17" ]; then
    echo "!! 产物依赖了高于 GLIBC_2.17 的符号：${VERS}" >&2
    exit 1
fi

# 必须仍然导出 statx（LD_PRELOAD 拦截入口）
if ! nm -D --defined-only "${TMP_OUT}" 2>/dev/null | grep -q ' statx$'; then
    echo "!! 产物没有导出 statx 符号" >&2
    exit 1
fi

mv -f "${TMP_OUT}" "${OUT}"
trap - EXIT
echo "==> 完成：$(ls -lh "${OUT}" | awk '{print $5}')（SHA256 $(sha256sum "${OUT}" | awk '{print $1}')）"
