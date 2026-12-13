#!/bin/sh
# DracoKN - scripts/check-serial.sh
# 串口 golden 回归: 用 qemu -kernel 跑 dist/dracokn.bin, 与 golden 文件逐行比对
#
#   用法: sh scripts/check-serial.sh [golden] [timeout]
#   默认: golden = tests/golden/serial-native.txt, timeout = 15 秒
#
# 设计要点:
#   * 只用 sh + qemu, 不依赖 GNAT/Rust 工具链 (沙箱 / CI runner 都能跑)
#   * QEMU 不会自己退出, 用后台启动 + 定时 kill 收口
#   * 比对前统一去 CR, 忽略尾部空行; 出现二进制乱码直接判 FAIL
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
GOLDEN=${1:-"$ROOT/tests/golden/serial-native.txt"}
WAIT=${2:-15}
BIN="$ROOT/dist/dracokn.bin"
OUT=${TMPDIR:-/tmp}/dracokn-serial.$$.log

[ -f "$BIN" ] || { echo "FAIL: 缺少 $BIN"; exit 1; }
[ -f "$GOLDEN" ] || { echo "FAIL: 缺少 golden $GOLDEN"; exit 1; }

echo "[check-serial] kernel = $BIN ($(md5sum "$BIN" | cut -d' ' -f1))"
qemu-system-x86_64 -kernel "$BIN" -display none -no-reboot \
    -serial "file:$OUT" >/dev/null 2>&1 &
QPID=$!
i=0
while [ "$i" -lt "$WAIT" ]; do
    sleep 1
    i=$((i+1))
done
kill "$QPID" 2>/dev/null || true
wait "$QPID" 2>/dev/null || true

tr -d '\r' < "$OUT" > "$OUT.clean"
sed -e :a -e '/^$/{$d;N;ba' -e '}' "$GOLDEN" > "$OUT.gold"

if grep -q 'unsafe precondition\|index out of bounds\|M-' "$OUT.clean"; then
    echo "FAIL: 串口出现 panic / 乱码"
    exit 2
fi

if diff -u "$OUT.gold" "$OUT.clean" > "$OUT.diff"; then
    echo "OK: 串口输出与 golden 完全一致 ($(wc -l < "$OUT.clean") 行)"
    rm -f "$OUT" "$OUT.clean" "$OUT.gold" "$OUT.diff"
else
    echo "FAIL: 串口输出与 golden 不一致, diff 如下:"
    head -40 "$OUT.diff"
    echo "(原日志: $OUT)"
    exit 3
fi
