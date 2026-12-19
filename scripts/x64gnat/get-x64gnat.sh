#!/bin/sh
# ============================================================
#  get-x64gnat.sh — 安装 x86_64 版 gnat1 (供沙箱内 x64 构建使用)
#
#  背景: Alpine aarch64 沙箱的 gcc-gnat 只有 aarch64 后端。
#        64 位内核需要 x86-64 的目标文件 → 下载 x86_64 的 gcc-gnat apk,
#        解到 $X64GNAT_ROOT, 用 qemu-x86_64 跑 gnat1 (产出 x86-64 汇编)。
#
#  用法: sh scripts/x64gnat/get-x64gnat.sh
#  之后: sh x64/build64.sh        (自动探测 NATIVE=2)
#  环境: X64GNAT_ROOT (默认 /tmp/x64tool/root)
# ============================================================
set -eu
ROOT="${X64GNAT_ROOT:-/tmp/x64tool/root}"
CACHE="${X64GNAT_CACHE:-/tmp/x64tool/pkgs}"
BASE="https://dl-cdn.alpinelinux.org/alpine/v3.21/main/x86_64"
mkdir -p "$ROOT" "$CACHE"

fetch() { # $1=apk 文件名
    [ -f "$CACHE/$1" ] || curl -fsSL --retry 3 -o "$CACHE/$1" "$BASE/$1"
    tar -xzf "$CACHE/$1" -C "$ROOT" 2>/dev/null || true
}

# gnat1 本体 + 它依赖的共享库 (musl 必须是 x86_64 版!)
for n in gcc-gnat-14.2.0-r4.apk musl-1.2.5-r12.apk \
         isl26-0.26-r1.apk mpc1-1.3.1-r1.apk mpfr4-4.2.1-r0.apk \
         gmp-6.3.0-r2.apk zlib-1.4-r0.apk; do
    echo "fetch $n"; fetch "$n"
done

GNAT1="$ROOT/usr/libexec/gcc/x86_64-alpine-linux-musl/14.2.0/gnat1"
[ -x "$GNAT1" ] || { echo "x64gnat: 缺少 $GNAT1" >&2; exit 66; }
QEMU_LD_PREFIX="$ROOT" qemu-x86_64 "$GNAT1" -v >/dev/null 2>&1 || true
echo "x64gnat 就绪: $GNAT1"
echo "验证: QEMU_LD_PREFIX=$ROOT qemu-x86_64 $GNAT1 -v"
