#!/bin/bash
# DracoKN 源码预处理: 从 GNAT 生成的 AArch64 汇编产出干净 ELF32 目标代码
set -e
cd "$(dirname "$0")/ada"
OUT=../../build/ada
mkdir -p "$OUT"

for unit in dracokn_main dracokn_boot dracokn-kernel dracokn-serial; do
  echo "=== $unit"
  gcc -S -O2 -gnatp -gnat2012 -gnatA -fno-pie "$unit.adb" -o "$OUT/$unit.a64.s"
  # 提取 fnstcw
  gcc -S -O2 -gnatp -fno-pie \
      -fleading-underscore -ffixed-d0 -ffixed-d1 -ffixed-d2 -ffixed-d3 \
      -ffixed-d4 -ffixed-d5 -ffixed-d6 -ffixed-d7 \
      -ffixed-v0 -ffixed-v1 -ffixed-v2 -ffixed-v3 \
      "$unit.adb" -o "$OUT/$unit.samp.s"
done
echo done
