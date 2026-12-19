#!/bin/sh
# ============================================================
#  i386gnat.sh — 在 aarch64 沙箱里用 i386 gnat1 原生编译 Ada
#  背景: 沙箱 gcc-gnat 只有 aarch64 后端; AArch64 汇编经 x86ify 直译
#        的路径在 GCC 14 下会产生 VRF 状态破坏 (Ada 阶段 panic)。
#        办法: 下载 i386 的 gcc-gnat apk, 解到 $X86GNAT_ROOT,
#        用 qemu-i386 跑 gnat1, 直接产出 i386 汇编。
#  用法:  sh i386gnat.sh <outdir> <unit1.adb> [unit2.adb ...]
#  环境:  X86GNAT_ROOT (默认 /tmp/x86tool/root)
# ============================================================
set -eu
ROOT="${X86GNAT_ROOT:-/tmp/x86tool/root}"
GNAT1="$ROOT/usr/libexec/gcc/i586-alpine-linux-musl/14.2.0/gnat1"
OUT="${1:?outdir}"; shift
[ -x "$GNAT1" ] || { echo "i386gnat: 缺少 $GNAT1 (见 tools/get-i386gnat.sh)" >&2; exit 66; }
export QEMU_LD_PREFIX="$ROOT"
mkdir -p "$OUT"
for u in "$@"; do
    b="$(basename "$u" .adb)"
    qemu-i386 "$GNAT1" -quiet -dumpbase "$b.adb" -O0 -gnatp -gnat2012 -gnatA \
        -fno-pie -fno-stack-protector -o "$OUT/$b.s" "$u"
done
