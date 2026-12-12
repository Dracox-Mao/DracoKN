#!/bin/bash
# ============================================================
#  DracoKN - scripts/a64_to_x86.sh
#  把 GNAT 生成的 AArch64 汇编源码 翻译 成可用的 x86 目标文件
#  做法:
#    1. 文本级把 GNAT 后端产生的 x86 方言 (.cfi, .p2align,,15) 清洗
#    2. 用 clang -target i386-linux-gnu 汇编
#  只支持无浮点/无 SIMD 的整数内核代码 (本内核满足)
# ============================================================
set -eu
IN="$1"
OUT="$2"

sed -e 's/^\t\.arch armv8-a$/\t.arch i386/' \
    -e 's/^\t\.cfi_startproc$//' \
    -e 's/^\t\.cfi_endproc$//' \
    -e 's/^\t\.cfi_[a-z_]*.*$//' \
    -e 's/^\t\.p2align 5,,15$/\t.p2align 4/' \
    -e 's/^\t\.p2align 3$/\t.p2align 2/' \
    "$IN" > /tmp/dracokn_clean.s

clang -x assembler -c -nostdlib -target i386-linux-gnu -fno-pic \
      /tmp/dracokn_clean.s -o "$OUT"
