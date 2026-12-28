#!/usr/bin/env python3
# Linux Deploy —— /usr/bin/systemctl 启动垫片（shim）
#
# 真正的实现放在 /usr/lib/systemctl/systemctl_impl.py。
# 为什么要拆开：Python 作为"脚本"运行时不会缓存字节码，每次调用都要重新编译
# 约 350KB 源码 —— 实测每次 0.25 秒 CPU、峰值 35MB 内存。拆成可 import 的模块后，
# Python 会把编译结果缓存进 __pycache__，后续调用约 0.06 秒。
# 对使用者完全透明：参数、退出码、输出、环境变量行为都与原来的单文件版一致。
import sys

_LIB_DIR = "/usr/lib/systemctl"

if _LIB_DIR not in sys.path:
    sys.path.insert(0, _LIB_DIR)

try:
    import systemctl_impl as _impl
except ImportError as _e:  # 实现文件缺失（例如只拷贝了垫片）
    sys.stderr.write("systemctl: 找不到实现文件 %s/systemctl_impl.py（%s）\n" % (_LIB_DIR, _e))
    sys.stderr.write("systemctl: 请重新部署容器，或执行 cli.sh -c <配置名> start 修复\n")
    sys.exit(1)

if __name__ == "__main__":
    sys.exit(_impl.main())
