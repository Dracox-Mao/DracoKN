#!/bin/sh
# ============================================================
#  DracoKN - scripts/x86-native-test.sh
#  P0 (2026-12-13 x86 真机唯一窗口): 原生 i386 GNAT 验证脚本
#
#  目标: 排除 VRF 直译变量, 拿到「Ada 原生编译后是否仍 panic」
#        的确定结论, 并把环境信息 / 构建日志 / 串口原始输出
#        全部落盘到 build/native-test/, 供带回沙箱继续分析。
#
#  用法:  sh scripts/x86-native-test.sh
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/build/native-test"
mkdir -p "$LOG"

step() { echo; echo "==> $*"; }

# ------------------------------------------------------------
step "1/4 记录 x86 真机环境 (P1 要求)"
{
    echo "== date ==";        date
    echo "== uname ==";      uname -a
    echo "== gcc ==";        gcc --version | head -1
    echo "== gnat ==";       gnat --version | head -1
    echo "== ld ==";         ld --version | head -1
    echo "== nasm ==";       nasm -v
    echo "== rustc ==";      rustc --version 2>/dev/null || echo "(rustc not in PATH)"
    echo "== qemu ==";       qemu-system-x86_64 --version | head -1
} > "$LOG/env.txt" 2>&1
cat "$LOG/env.txt"

# ------------------------------------------------------------
step "2/4 原生构建 (NATIVE=1, 绕过 x86ify/VRF)"
( cd "$ROOT" && sh scripts/build.sh ) > "$LOG/build.log" 2>&1 \
    && echo "    构建成功, 日志: build/native-test/build.log" \
    || { echo "    !! 构建失败 (结论分支 C: 编译不过), 日志如下"; cat "$LOG/build.log"; exit 1; }
tail -12 "$LOG/build.log"

# ------------------------------------------------------------
step "3/4 QEMU 实测: -kernel 直启, 串口落盘 30 秒"
# Ada 末尾是 idle loop, 不会退出 -> timeout 杀掉属预期
timeout --signal=TERM 30 \
    qemu-system-x86_64 -kernel "$ROOT/dist/dracokn.bin" \
        -m 128 -display none -no-reboot \
        -serial file:"$LOG/qemu-serial.log" || true
echo "    串口输出已保存: build/native-test/qemu-serial.log"

# ------------------------------------------------------------
step "4/4 Ada 阶段判定 (P0 1.5)"
cp "$LOG/qemu-serial.log" "$LOG/qemu-serial.raw.txt"
echo "---------------- 串口原始输出 (尾部 60 行) ----------------"
tail -60 "$LOG/qemu-serial.log"
echo "----------------------------------------------------------"
if grep -q '\[ADA\]' "$LOG/qemu-serial.log"; then
    if grep -q 'demo finished, idling' "$LOG/qemu-serial.log"; then
        echo "结论: [PASS] Ada 原生阶段完整跑完 (Put/Put_Int/Put_Hex 全部输出) — VRF 直译确认为元凶"
    else
        echo "结论: [PARTIAL] Ada 阶段有输出但未跑完 — 记录中断点, 问题收窄到 Ada 源码具体函数"
    fi
elif grep -q 'PANIC' "$LOG/qemu-serial.log"; then
    echo "结论: [FAIL] Ada 原生编译后仍 panic — 问题在 Ada 源码本身 (假设 A/B/C/D 作废条件未成立)"
else
    echo "结论: [FAIL] 未看到任何 [ADA] 输出 — 检查链接/入口, 串口日志已存档"
fi
echo
echo "全部证据目录: $LOG"
ls -lh "$LOG"
