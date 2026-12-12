#!/bin/sh
# ============================================================
#  Draco Star — scripts/install.sh
#  把 Draco Star 安装到系统前缀 (需要 Ruler 权限)
#    ./install.sh            安装到 /usr (Ruler)
#    ./install.sh <prefix>   安装到指定前缀
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${1:-/usr}"

if [ "$(id -u)" != "0" ]; then
    echo "install.sh: 需要 Ruler 权限 —— 请运行 ruto $0 $*" >&2
    exit 77
fi

echo "Draco Star -> $PREFIX"
install -d "$PREFIX/bin" "$PREFIX/share/dra"
install -m 755 "$ROOT/bin/dra"  "$PREFIX/bin/dra"
install -m 755 "$ROOT/bin/ru"   "$PREFIX/bin/ru"
install -m 755 "$ROOT/bin/ruto" "$PREFIX/bin/ruto"
install -m 644 "$ROOT/etc/dra.conf" "$PREFIX/share/dra/dra.conf"

# 系统路径下的配置与数据目录
mkdir -p /etc/dra /var/cache/dra /var/lib/dra /var/log /run

echo
echo "  包管理器 : dra"
echo "  超级用户 : Ruler"
echo "  切换用户 : ru"
echo "  单次提权 : ruto dra <command>"
echo "  安装示例 : ruto dra install hello-editor"
