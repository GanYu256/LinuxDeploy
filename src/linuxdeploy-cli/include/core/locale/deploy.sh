#!/bin/sh
# Linux Deploy Component
# (c) Anton Skshidlevsky <meefik@gmail.com>, GPLv3

[ -n "${LOCALE}" ] || LOCALE="${LANG}"
[ -n "${LOCALE}" ] || LOCALE="C"

# 中文环境开关：默认开启；只有显式 false/0/no/off 才关闭。
# 旧配置没有 ZH_CN 键时也按开启处理，保证升级后默认切中文。
zh_cn_enabled()
{
    case "${ZH_CN}" in
    false|FALSE|0|no|NO|off|OFF)
        return 1
    ;;
    esac
    return 0
}

# Debian / Ubuntu / Kali：非交互地把 en_US.UTF-8、zh_CN.UTF-8 生成出来，
# 并写入与 zh_CN-install.sh 一致的完整中文环境变量。
configure_zh_cn()
{
    local locale_gen="${CHROOT_DIR}/etc/locale.gen"
    if [ -f "${locale_gen}" ]; then
        sed -i -E \
            -e 's/^# *en_US\.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' \
            -e 's/^# *zh_CN\.UTF-8 UTF-8/zh_CN.UTF-8 UTF-8/' \
            "${locale_gen}"
        grep -q '^en_US\.UTF-8 UTF-8' "${locale_gen}" || echo 'en_US.UTF-8 UTF-8' >> "${locale_gen}"
        grep -q '^zh_CN\.UTF-8 UTF-8' "${locale_gen}" || echo 'zh_CN.UTF-8 UTF-8' >> "${locale_gen}"
    else
        msg "[警告] 缺少 ${locale_gen}，无法生成中文 locale"
    fi

    # 生成语言环境；失败不阻断部署，但明确告警。
    if ! chroot_exec -u root locale-gen; then
        msg "[警告] locale-gen 执行失败，中文 locale 可能未生成"
    fi

    cat > "${CHROOT_DIR}/etc/default/locale" <<'EOF'

LANG=zh_CN.UTF-8
LANGUAGE=zh_CN:zh:en_US:en
LC_NUMERIC=zh_CN.UTF-8
LC_TIME=zh_CN.UTF-8
LC_MONETARY=zh_CN.UTF-8
LC_PAPER=zh_CN.UTF-8
LC_IDENTIFICATION=zh_CN.UTF-8
LC_NAME=zh_CN.UTF-8
LC_ADDRESS=zh_CN.UTF-8
LC_TELEPHONE=zh_CN.UTF-8
LC_MEASUREMENT=zh_CN.UTF-8
LC_ALL=zh_CN.UTF-8
EOF

    # 供后续组件（如 desktop-base）读取到当前语言。
    LOCALE="zh_CN.UTF-8"
    msg "[通过] 已设置中文环境（zh_CN.UTF-8 / en_US.UTF-8）"
    return 0
}

do_configure()
{
    msg ":: 正在配置 ${COMPONENT} ... "

    # 中文开关只作用于 Debian/Ubuntu/Kali（脚本 zh_CN-install.sh 的目标系统）。
    # 其他发行版保持原有 LOCALE 行为，避免在 musl 或非 glibc 环境里生成失败。
    case "${DISTRIB}" in
    debian|ubuntu|kali)
        if zh_cn_enabled; then
            configure_zh_cn
            return 0
        fi
    ;;
    esac

    if $(echo ${LOCALE} | grep -q '\.'); then
        local inputfile=$(echo ${LOCALE} | awk -F. '{print $1}')
        local charmapfile=$(echo ${LOCALE} | awk -F. '{print $2}')
        chroot_exec -u root localedef -i ${inputfile} -c -f ${charmapfile} ${LOCALE}
    fi
    case "${DISTRIB}" in
    debian|ubuntu|kali)
        echo "LANG=${LOCALE}" > "${CHROOT_DIR}/etc/default/locale"
    ;;
    archlinux|centos)
        echo "LANG=${LOCALE}" > "${CHROOT_DIR}/etc/locale.conf"
    ;;
    fedora)
        echo "LANG=${LOCALE}" > "${CHROOT_DIR}/etc/sysconfig/i18n"
    ;;
    slackware)
        sed -i "s|^export LANG=.*|export LANG=${LOCALE}|g" "${CHROOT_DIR}/etc/profile.d/lang.sh"
    ;;
    alpine)
      echo "LANG=${LOCALE}" > "${CHROOT_DIR}/etc/profile.d/lang.sh"
    ;;
    esac
    return 0
}

do_help()
{
cat <<EOF
   --locale="${LOCALE}"
     Localization, e.g. "en_US.UTF-8".
   --zh-cn="true"
     自动切换中文环境（默认 true；仅 Debian/Ubuntu/Kali 生效）。

EOF
}
