#!/bin/sh
# ============================================================
#  DracoKN - scripts/build.sh
#  三语言 (Ada x Rust x Assembly) 裸机内核一键构建
#
#  两种模式 (P0 1.2, 2026-12-13 x86 真机窗口新增):
#    NATIVE=1 (默认): Ada 用原生 gcc -m32 直接产出 i386 ELF,
#                     完全绕过 x86ify.py / VRF / vstack
#    NATIVE=0       : 原 AArch64 沙箱模式 (GNAT->a64汇编->x86ify 直译)
#
#  依赖 (Ubuntu x86_64, apt):
#    apt install gcc gnat gcc-multilib nasm binutils python3 \
#                xorriso mtools dosfstools clang lld
#    rustup toolchain 1.83.0 + rustup target add i686-unknown-linux-gnu
#
#  产物:
#    dist/dracokn.bin      Multiboot 32 位内核 (i386 ELF)
#    dist/DracoKN.iso      双引导 ISO (发行版镜像)
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OBJ="$ROOT/build"
DIST="$ROOT/dist"
mkdir -p "$OBJ/ada" "$OBJ/x86" "$DIST"

NATIVE="${NATIVE:-1}"

if [ "$NATIVE" = "1" ]; then
  LD=${LD:-ld}
  NM=${NM:-nm}
  OBJCOPY=${OBJCOPY:-objcopy}
else
  LD=x86_64-alpine-linux-musl-ld
  NM=x86_64-alpine-linux-musl-nm
  OBJCOPY=x86_64-alpine-linux-musl-objcopy
fi
CC_CLANG="clang -x assembler -c -nostdlib -target i386-linux-gnu -fno-pic"
PY=python3

PASS=0
step() { PASS=$((PASS+1)); echo; echo "==> [$PASS] $*"; }

# ------------------------------------------------------------
step "汇编汇编器 (nasm): boot / io / kernel / libc / trampoline"
nasm -f elf32 "$ROOT/boot/boot.asm"    -o "$OBJ/x86/boot.o"
nasm -f elf32 "$ROOT/boot/io.asm"      -o "$OBJ/x86/io.o"
nasm -f elf32 "$ROOT/kernel/kernel.asm" -o "$OBJ/x86/kernel.o"
nasm -f elf32 "$ROOT/boot/libc.asm"    -o "$OBJ/x86/libc.o"
nasm -f elf32 "$ROOT/boot/ada_trampoline.asm" -o "$OBJ/x86/tramp.o"
if [ "$NATIVE" = "1" ]; then
  echo "    ok: 5 个汇编目标文件 (原生模式, 不再编 ada_frame.s/VRF)"
else
  nasm -f elf32 "$ROOT/boot/ada_frame.s" -o "$OBJ/x86/frame.o"
  echo "    ok: 7 个汇编目标文件 (沙箱 x86ify 模式)"
fi

# ------------------------------------------------------------
step "编译 Rust 组件 (i686 bare-metal staticlib)"
export PATH="/root/.cargo/bin:$PATH"
export RUSTUP_HOME=${RUSTUP_HOME:-/root/.rustup}
# RUSTC 可直接指定独立安装的 rustc（如手动装到 /opt/rust183/bin/rustc），
# 此时不需要 rustup 代理，也就不能用 RUSTUP_TOOLCHAIN。
RUSTC_BIN=${RUSTC:-rustc}
case "$RUSTC_BIN" in
  */*) unset RUSTUP_TOOLCHAIN ;;      # 显式路径: 绕开 rustup 代理
  *)   if [ "$NATIVE" = "1" ]; then
         export RUSTUP_TOOLCHAIN=${RUSTUP_TOOLCHAIN:-1.83.0-x86_64-unknown-linux-gnu}
       else
         export RUSTUP_TOOLCHAIN=1.83.0-aarch64-unknown-linux-musl
       fi ;;
esac
( cd "$ROOT" && RUST_MIN_STACK=33554432 "$RUSTC_BIN" --edition 2021 \
    --target i686-unknown-linux-gnu --crate-type staticlib --crate-name dracokn \
    -C panic=abort -C relocation-model=static -C target-feature=-sse2 \
    kernel/dracokn.rs -o "$OBJ/librust.a" )
echo "    ok: $(ls -lh "$OBJ/librust.a" | awk '{print $5}') librust.a"

# ------------------------------------------------------------
step "编译 Ada 组件 (模式: NATIVE=$NATIVE)"
cp "$ROOT"/kernel/*.ads "$ROOT"/kernel/*.adb "$OBJ/ada/" 2>/dev/null || true

if [ "$NATIVE" = "2" ]; then
  # NATIVE=2: 沙箱内没有 gcc -m32, 但可以用 i386 的 gnat1 经 qemu-i386 跑
  #   → 直接产出 i386 汇编, 完全绕开 x86ify/VRF (与 NATIVE=1 等价的结果)
  #   需要先跑 scripts/i386gnat/get-i386gnat.sh 装好 i386 gnat 工具链
  #   (X86GNAT_ROOT 默认 /tmp/x86tool/root)
  sh "$ROOT/scripts/i386gnat/i386gnat.sh" "$OBJ/x86" \
      "$OBJ/ada/dracokn_main.adb" "$OBJ/ada/dracokn_boot.adb" \
      "$OBJ/ada/dracokn_init.adb" "$OBJ/ada/dracokn_sys.adb" \
      "$OBJ/ada/dracokn_serial.adb"
  for u in dracokn_main dracokn_boot dracokn_init dracokn_sys dracokn_serial; do
      $CC_CLANG "$OBJ/x86/$u.s" -o "$OBJ/x86/$u.o"
  done
  $OBJCOPY --redefine-sym _ada_dracokn_boot=dracokn_boot_ada \
           "$OBJ/x86/dracokn_boot.o" "$OBJ/x86/dracokn_boot_ada.o"
  rm -f "$OBJ/x86/dracokn_boot.o"
  echo "    ok: 5 个原生 i386 Ada 目标文件 (i386 gnat1 via qemu-i386, 无 VRF)"
elif [ "$NATIVE" = "1" ]; then
  # P0 1.2: 原生 gcc -m32 直接编译 Ada -> i386 ELF 对象, 不再经过 x86ify.py
  #   -fno-stack-protector : 消除 __stack_chk_guard/Fail 变量 (P0 实验要求干净)
  #   -fcf-protection=none : 避免 Ubuntu gcc 默认 CET 注记噪音
  #   -fno-pie             : Ubuntu gcc 默认 PIE, 裸机必须关闭
  ( cd "$OBJ/ada" && \
    for u in dracokn_main dracokn_boot dracokn_init dracokn_sys dracokn_serial; do
        gcc -m32 -c -O0 -gnatp -gnat2012 -gnatA \
            -fno-pie -fno-stack-protector -fcf-protection=none \
            "$u.adb" -o "$OBJ/x86/$u.o"
    done )
  # dracokn_boot 由汇编外壳 draco_ada_boot 调用, 重命名避免与外壳重名
  $OBJCOPY --redefine-sym _ada_dracokn_boot=dracokn_boot_ada \
           "$OBJ/x86/dracokn_boot.o" "$OBJ/x86/dracokn_boot_ada.o"
  rm -f "$OBJ/x86/dracokn_boot.o"
  echo "    ok: 5 个原生 Ada 目标文件 (gcc -m32, 无 VRF 无直译)"
else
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
fi

# ------------------------------------------------------------
step "链接内核 (i386 Multiboot, 加载基址 0x100000)"
if [ "$NATIVE" = "1" ] || [ "$NATIVE" = "2" ]; then
  FRAME_OBJ=""
else
  FRAME_OBJ="$OBJ/x86/frame.o"
fi
$LD -m elf_i386 -T "$ROOT/boot/link.ld" -nostdlib --build-id=none -e _start \
    -o "$DIST/dracokn.bin" \
    "$OBJ/x86/boot.o" "$OBJ/x86/libc.o" "$OBJ/x86/tramp.o" \
    $FRAME_OBJ "$OBJ/x86/kernel.o" \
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
