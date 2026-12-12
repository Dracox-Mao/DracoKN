#!/bin/sh
# ============================================================
#  DracoKN - scripts/build.sh
#  三语言 (Ada x Rust x Assembly) 裸机内核一键构建
#
#  依赖 (Alpine aarch64 沙箱):
#    apk add gcc-gnat nasm binutils-x86_64 qemu-system-x86_64
#    rustup toolchain 1.83.0 + rustup target add i686-unknown-linux-gnu
#
#  产物:
#    dist/dracokn.bin      Multiboot 32 位内核 (i386 ELF)
#    dist/DracoKN.iso      GRUB 可引导 ISO (发行版镜像)
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OBJ="$ROOT/build"
DIST="$ROOT/dist"
mkdir -p "$OBJ/ada" "$OBJ/x86" "$DIST"

LD=x86_64-alpine-linux-musl-ld
NM=x86_64-alpine-linux-musl-nm
OBJCOPY=x86_64-alpine-linux-musl-objcopy
CC_CLANG="clang -x assembler -c -nostdlib -target i386-linux-gnu -fno-pic"
PY=python3

PASS=0
step() { PASS=$((PASS+1)); echo; echo "==> [$PASS] $*"; }

# ------------------------------------------------------------
step "汇编汇编器 (nasm): boot / io / kernel / libc / frame / trampoline"
nasm -f elf32 "$ROOT/boot/boot.asm"    -o "$OBJ/x86/boot.o"
nasm -f elf32 "$ROOT/boot/io.asm"      -o "$OBJ/x86/io.o"
nasm -f elf32 "$ROOT/kernel/kernel.asm" -o "$OBJ/x86/kernel.o"
nasm -f elf32 "$ROOT/boot/libc.asm"    -o "$OBJ/x86/libc.o"
nasm -f elf32 "$ROOT/boot/ada_frame.s" -o "$OBJ/x86/frame.o"
nasm -f elf32 "$ROOT/boot/ada_trampoline.asm" -o "$OBJ/x86/tramp.o"
echo "    ok: 7 个汇编目标文件"

# ------------------------------------------------------------
step "编译 Rust 组件 (i686 bare-metal staticlib)"
export PATH="/root/.cargo/bin:$PATH"
export RUSTUP_HOME=/root/.rustup
export RUSTUP_TOOLCHAIN=1.83.0-aarch64-unknown-linux-musl
( cd "$ROOT" && RUST_MIN_STACK=33554432 rustc --edition 2021 \
    --target i686-unknown-linux-gnu --crate-type staticlib --crate-name dracokn \
    -C panic=abort -C relocation-model=static -C target-feature=-sse2 \
    kernel/dracokn.rs -o "$OBJ/librust.a" )
echo "    ok: $(ls -lh "$OBJ/librust.a" | awk '{print $5}') librust.a"

# ------------------------------------------------------------
step "编译 Ada 组件 (GNAT -> AArch64 汇编 -> x86ify -> x86)"
cp "$ROOT"/kernel/*.ads "$ROOT"/kernel/*.adb "$OBJ/ada/" 2>/dev/null || true

# GNAT 生成的汇编片段里有 aarch64 后端专用的整数指令, 逐单元直译
( cd "$OBJ/ada" && \
  for u in dracokn_main dracokn_boot dracokn_init dracokn_sys dracokn_serial; do
      gcc -S -O0 -fstack-clash-protection -gnatp -gnat2012 -gnatA -fno-pie "$u.adb" -o "$OBJ/x86/$u.a64.s"
  done )

for f in dracokn_main dracokn_boot dracokn_init dracokn_sys dracokn_serial; do
    $PY "$ROOT/scripts/x86ify.py" "$OBJ/x86/$f.a64.s" "$OBJ/x86/$f.x86.s" "$f"
    $CC_CLANG "$OBJ/x86/$f.x86.s" -o "$OBJ/x86/$f.o"
done
# dracokn_boot 由汇编外壳 draco_ada_boot 调用, 重命名避免与外壳重名
$OBJCOPY --redefine-sym _ada_dracokn_boot=dracokn_boot_ada \
         "$OBJ/x86/dracokn_boot.o" "$OBJ/x86/dracokn_boot_ada.o"
rm -f "$OBJ/x86/dracokn_boot.o"
echo "    ok: $(ls "$OBJ/x86"/*.o | wc -l) 个 Ada 直译目标文件"

# ------------------------------------------------------------
step "链接内核 (i386 Multiboot, 加载基址 0x100000)"
$LD -m elf_i386 -T "$ROOT/boot/link.ld" -nostdlib --build-id=none -e _start \
    -o "$DIST/dracokn.bin" \
    "$OBJ/x86/boot.o" "$OBJ/x86/libc.o" "$OBJ/x86/tramp.o" \
    "$OBJ/x86/frame.o" "$OBJ/x86/kernel.o" \
    "$OBJ/librust.a" \
    "$OBJ/x86/dracokn_main.o" "$OBJ/x86/dracokn_boot_ada.o" \
    "$OBJ/x86/dracokn_init.o" "$OBJ/x86/dracokn_sys.o" "$OBJ/x86/dracokn_serial.o" 2>&1 | grep -v 'RWX' || true

echo "    ok: $(ls -lh "$DIST/dracokn.bin" | awk '{print $5}') dracokn.bin"
$NM "$DIST/dracokn.bin" | grep -E ' (T|t) (_start|dracokn_init|draco_ada_boot|dracokn_boot_ada|dracokn__kernel__show_banner|draco_mul32)' | sed 's/^/      /'

# ------------------------------------------------------------
step "构建 GRUB 可引导 ISO (最小 DracoKN 发行版)"
sh "$ROOT/scripts/mkiso.sh"

echo
echo "================ DracoKN 构建完成 ================"
ls -lh "$DIST"
