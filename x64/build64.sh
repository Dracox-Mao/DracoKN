#!/bin/sh
# ============================================================
#  DracoKN x64 - x64/build64.sh
#  三语言 (Ada x Rust x Assembly) 裸机内核 —— x86-64 Long Mode 构建
#
#  与 32 位版 build.sh 的区别:
#    * Rust: --target x86_64-unknown-none (no_std 源码不变)
#    * Ada : 原生 gcc (x86-64) 或 i386/aarch64 沙箱的 qemu 交叉 gnat1
#    * ASM : nasm -f elf64，System V AMD64 ABI 寄存器传参
#    * 链接: x86_64 ld -T x64/link64.ld
#    * 引导: EFI 直接加载 ELF64 并保持 Long Mode (见 bootx64_64.c)
#
#  两种环境 (自动探测):
#    NATIVE=1 : 本机 gcc 能直接产出 x86-64 目标文件 (Ubuntu x86_64 / 原生)
#    NATIVE=2 : 沙箱 (Alpine aarch64) — 用 qemu-x86_64 跑 x86_64 的 gnat1
#               (scripts/x64gnat/get-x64gnat.sh 装好的 $X64GNAT_ROOT)
#               Rust 用 rustlib 里的 x86_64-unknown-none sysroot
#
#  产物: dist/dracokn64.bin  (ELF64, 加载基址 0x100000)
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OBJ="$ROOT/x64/obj"
DIST="$ROOT/dist"
mkdir -p "$OBJ/ada" "$OBJ/x64" "$DIST"

NATIVE="${NATIVE:-auto}"

PASS=0
step() { PASS=$((PASS+1)); echo; echo "==> [$PASS] $*"; }

# ---- 探测链接器: 原生 ld 或 Alpine 的 x86_64 ld ----
LD_BIN="${LD:-}"
if [ -z "$LD_BIN" ]; then
  for c in ld x86_64-linux-gnu-ld x86_64-alpine-linux-musl-ld; do
    if command -v "$c" >/dev/null 2>&1 && "$c" -V 2>/dev/null | grep -q 'elf_x86_64\|x86-64'; then
      LD_BIN="$c"; break
    fi
  done
fi
[ -n "$LD_BIN" ] || { echo "找不到能链接 elf_x86_64 的 ld" >&2; exit 1; }
OBJCOPY_BIN="${OBJCOPY:-objcopy}"
NM_BIN="${NM:-nm}"
case "$LD_BIN" in
  x86_64-alpine-*) OBJCOPY_BIN=x86_64-alpine-linux-musl-objcopy; NM_BIN=x86_64-alpine-linux-musl-nm ;;
esac

# ---- 探测 Ada 编译器路径 ----
if [ "$NATIVE" = "auto" ]; then
  # 本机 gcc 能直接产出 EM_X86_64 目标文件?
  printf 'int x;\n' > /tmp/.dkn_probe.c
  if gcc -c /tmp/.dkn_probe.c -o /tmp/.dkn_probe.o 2>/dev/null && \
     (readelf -h /tmp/.dkn_probe.o 2>/dev/null | grep -q 'X86-64' || \
      od -An -tx1 -j18 -N2 /tmp/.dkn_probe.o 2>/dev/null | grep -q '3e 00'); then
    NATIVE=1
  else
    NATIVE=2
  fi
  rm -f /tmp/.dkn_probe.c /tmp/.dkn_probe.o
fi
echo "==> NATIVE=$NATIVE   ld=$LD_BIN"

# ---- 探测 Rust 目标 ----
RUSTC_BIN="${RUSTC:-}"
if [ -z "$RUSTC_BIN" ]; then
  if [ -x /root/.rustup/toolchains/1.83.0-aarch64-unknown-linux-musl/bin/rustc ]; then
    RUSTC_BIN=/root/.rustup/toolchains/1.83.0-aarch64-unknown-linux-musl/bin/rustc
  else
    RUSTC_BIN=rustc
  fi
fi
# 有 x86_64-unknown-none 的 sysroot 就用它 (裸机, 无 std, 沙箱可复现)
RUST_TARGET="${RUST_TARGET:-}"
if [ -z "$RUST_TARGET" ]; then
  SYSROOT="$("$RUSTC_BIN" --print sysroot 2>/dev/null || true)"
  if [ -d "$SYSROOT/lib/rustlib/x86_64-unknown-none/lib" ]; then
    RUST_TARGET=x86_64-unknown-none
  else
    RUST_TARGET=x86_64-unknown-linux-gnu
  fi
fi
echo "==> rustc=$RUSTC_BIN  target=$RUST_TARGET"

# ------------------------------------------------------------
step "汇编 64 位汇编组件 (nasm -f elf64)"
nasm -f elf64 "$ROOT/x64/boot64.asm"          -o "$OBJ/x64/boot64.o"
nasm -f elf64 "$ROOT/x64/libc64.asm"          -o "$OBJ/x64/libc64.o"
nasm -f elf64 "$ROOT/x64/kernel64.asm"        -o "$OBJ/x64/kernel64.o"
nasm -f elf64 "$ROOT/x64/ada_trampoline64.asm" -o "$OBJ/x64/tramp64.o"
echo "    ok: 4 个 elf64 目标文件"

# ------------------------------------------------------------
step "编译 Rust 组件 (no_std staticlib, 源码不变)"
"$RUSTC_BIN" --edition 2021 --target "$RUST_TARGET" \
    --crate-type staticlib --crate-name dracokn \
    -C panic=abort -C relocation-model=static \
    "$ROOT/kernel/dracokn.rs" -o "$OBJ/librust64.a" 2>/tmp/rust64_warn.log || {
        echo "    Rust 编译失败:"; cat /tmp/rust64_warn.log; exit 1;
    }
echo "    ok: $(ls -lh "$OBJ/librust64.a" | awk '{print $5}') librust64.a ($(wc -l < /tmp/rust64_warn.log) 行警告)"

# ------------------------------------------------------------
step "编译 Ada 组件 (模式: NATIVE=$NATIVE)"
cp "$ROOT"/kernel/*.ads "$ROOT"/kernel/*.adb "$OBJ/ada/" 2>/dev/null || true

if [ "$NATIVE" = "1" ]; then
  # 原生 gcc, 直接产出 x86-64 ELF 目标
  ( cd "$OBJ/ada" && \
    for u in dracokn_main dracokn_boot dracokn_init dracokn_sys dracokn_serial; do
        gcc -c -O0 -gnatp -gnat2012 -gnatA \
            -fno-pie -fno-stack-protector -fcf-protection=none \
            "$u.adb" -o "$u.o"
    done )
  echo "    ok: 5 个原生 x86-64 Ada 目标文件 (无 VRF 无转译)"
else
  # 沙箱: 用 x86_64 版 gnat1 (qemu-x86_64 跑) 产出 x86-64 汇编 -> clang 汇编
  X64GNAT_ROOT="${X64GNAT_ROOT:-/tmp/x64tool/root}"
  GNAT1="$X64GNAT_ROOT/usr/libexec/gcc/x86_64-alpine-linux-musl/14.2.0/gnat1"
  [ -x "$GNAT1" ] || {
      echo "    缺少 $GNAT1 — 先运行 sh scripts/x64gnat/get-x64gnat.sh" >&2; exit 66; }
  ( cd "$OBJ/ada" && \
    for u in dracokn_main dracokn_boot dracokn_init dracokn_sys dracokn_serial; do
        QEMU_LD_PREFIX="$X64GNAT_ROOT" qemu-x86_64 "$GNAT1" -quiet \
            -dumpbase "$u.adb" -O0 -gnatp -gnat2012 -gnatA \
            -fno-pie -fno-stack-protector -o "$u.s" "$u.adb"
        clang -x assembler -c -nostdlib -target x86_64-linux-gnu -fno-pic \
            "$u.s" -o "$u.o"
    done )
  echo "    ok: 5 个 x86-64 Ada 目标文件 (x86_64 gnat1 via qemu-x86_64)"
fi

# dracokn_boot 由汇编外壳调用，重命名避免与外壳重名
"$OBJCOPY_BIN" --redefine-sym _ada_dracokn_boot=dracokn_boot_ada \
    "$OBJ/ada/dracokn_boot.o" "$OBJ/ada/dracokn_boot_ada.o"

# ------------------------------------------------------------
step "链接 ELF64 内核 (基址 0x100000)"
"$LD_BIN" -m elf_x86_64 -T "$ROOT/x64/link64.ld" -nostdlib --build-id=none -e _start64 \
    -o "$DIST/dracokn64.bin" \
    "$OBJ/x64/boot64.o" "$OBJ/x64/libc64.o" "$OBJ/x64/kernel64.o" "$OBJ/x64/tramp64.o" \
    "$OBJ/librust64.a" \
    "$OBJ/ada/dracokn_main.o" "$OBJ/ada/dracokn_boot_ada.o" \
    "$OBJ/ada/dracokn_init.o" "$OBJ/ada/dracokn_sys.o" "$OBJ/ada/dracokn_serial.o" 2>&1 | grep -v 'RWX' || true

echo "    ok: $(ls -lh "$DIST/dracokn64.bin" | awk '{print $5}') dracokn64.bin"
echo "    格式: $(file -b "$DIST/dracokn64.bin" | cut -d, -f1-3)"
"$NM_BIN" "$DIST/dracokn64.bin" | grep -E ' (T|t) (_start64|dracokn_init|draco_ada_boot|dracokn_boot_ada|draco_mul32|htmlctl_main)' | sed 's/^/      /'

echo
echo "================ x86-64 内核构建完成 ================"
ls -lh "$DIST/dracokn64.bin"
