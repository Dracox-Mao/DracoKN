#!/usr/bin/env python3
"""
AAROS 桌面会话启动脚本（HTML 终端取代纯 CLI）
用法:
  sh scripts/aaros-desktop.sh            # 图形桌面（WebKit kiosk）
  sh scripts/aaros-desktop.sh --cli      # 强制纯 CLI
  sh scripts/aaros-desktop.sh --choose   # 开机时弹菜单选择

依赖 (Alpine):
  apk add cage webkit2gtk-4.1 weston     # 图形栈
"""
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HTML="$ROOT/web/aaros-terminal.html"
[ -f "$HTML" ] || HTML="$ROOT/web/index.html"

MODE="${1:-desktop}"

say() { printf '\033[1;36m[AAROS]\033[0m %s\n' "$*"; }

# ---------- 会话选择 ----------
choose() {
    printf '\n\033[1mAAROS 会话选择\033[0m\n'
    printf '  [1] 图形桌面  WebKit kiosk 显示 AAROS 终端 (默认)\n'
    printf '  [2] 纯 CLI    经典 Draco Star 文本终端\n'
    printf '  选择 [1/2] (5 秒后默认 1): '
    if [ -t 0 ]; then
        read -r -t 5 ans 2>/dev/null || ans=1
    else
        ans=1
    fi
    case "$ans" in 2|cli|c) MODE=cli;; *) MODE=desktop;; esac
}

case "$MODE" in
    --cli|cli)       MODE=cli ;;
    --choose|menu)   choose ;;
    *)               MODE=desktop ;;
esac

# ---------- 纯 CLI ----------
if [ "$MODE" = "cli" ]; then
    say "启动经典 CLI 会话 (Draco Star)"
    export PATH="$ROOT/dracostar/bin:$PATH"
    export DRACO_ROOT="$ROOT/dracostar"
    exec /bin/sh -l
fi

# ---------- 图形桌面 ----------
if [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && [ -e /dev/tty1 ]; then
    say "无显示服务，尝试 tty1 上启动 cage..."
fi

if ! command -v cage >/dev/null 2>&1; then
    say "未找到 cage，回落到纯 CLI（安装: apk add cage webkit2gtk-4.1）"
    exec sh "$0" --cli
fi

BROWSER=""
for b in epiphany webkit2gtk-launcher MiniBrowser; do
    command -v "$b" >/dev/null 2>&1 && BROWSER="$b" && break
done

if [ -z "$BROWSER" ]; then
    say "未找到 WebKit 浏览器组件，回落到纯 CLI"
    exec sh "$0" --cli
fi

say "启动 AAROS 图形桌面: $HTML"
exec cage -- "$BROWSER" --kiosk "file://$HTML"
