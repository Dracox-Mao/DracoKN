#!/bin/sh
# ============================================================
#  get-i386gnat.sh — 下载 i386 gcc+gnat apk 并解到 $X86GNAT_ROOT
#  (只取 gnat1 需要的: gcc 的 i586 二进制 + libgnat 头/库 + musl 运行时)
# ============================================================
set -eu
ROOT="${X86GNAT_ROOT:-/tmp/x86tool/root}"
BASE="https://dl-cdn.alpinelinux.org/alpine/v3.21/main/x86"
mkdir -p "$ROOT"
fetch() {  # $1=apk 文件名
    [ -f "/tmp/x86tool/$1" ] || curl -fsSL -o "/tmp/x86tool/$1" "$BASE/$1"
    tar -xzf "/tmp/x86tool/$1" -C "$ROOT" 2>/dev/null || true
}
for n in gcc-14.2.0-r4.apk gcc-gnat-14.2.0-r4.apk musl-1.2.5-r12.apk \
         isl26-0.26-r1.apk mpc1-1.3.1-r1.apk mpfr4-4.2.1-r0.apk \
         gmp-6.3.0-r2.apk zlib-1.4-r0.apk libgcc-14.2.0-r4.apk; do
    echo "fetch $n"; fetch "$n"
done
ls -l "$ROOT/usr/libexec/gcc/i586-alpine-linux-musl/14.2.0/gnat1"
