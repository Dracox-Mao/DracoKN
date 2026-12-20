#!/bin/sh
# ============================================================
#  DracoKN x64 - x64/mkiso64.sh
#  构建 BIOS + UEFI 双引导 ISO:
#    UEFI : BOOTX64.EFI (ELF64 loader, 保持 Long Mode) -> dracokn64.bin
#    BIOS : eltorito.img (告知性引导扇区，与 32 位发行版一致)
#  另附 32 位 legacy 内核 boot/dracokn32.bin（若已构建），便于 BIOS 用户 qemu -kernel
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
BUILD="$ROOT/x64/build"
ISO="$BUILD/iso"
EFI_BUILD="$BUILD/efi"
rm -rf "$BUILD"
mkdir -p "$ISO/EFI/BOOT" "$ISO/boot" "$EFI_BUILD"

echo "==> 编译 EFI x86_64 引导器 (ELF64 loader, 保持 Long Mode)"
clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
  -fshort-wchar -mno-red-zone -mno-stack-arg-probe -O2 \
  -c "$ROOT/x64/bootx64_64.c" -o "$EFI_BUILD/bootx64_64.o"
lld-link -subsystem:efi_application -nodefaultlib -dll -entry:efi_main \
  "$EFI_BUILD/bootx64_64.o" -out:"$EFI_BUILD/BOOTX64.EFI"
echo "    ok: $(file -b "$EFI_BUILD/BOOTX64.EFI" | cut -d, -f1)"

# 可选桌面: KIOSK.EFI (UEFI framebuffer 桌面渲染器, 思源黑体点阵)
if [ -f "$ROOT/boot/efi/kiosk.c" ]; then
  echo "==> 编译 KIOSK.EFI (UEFI 桌面渲染器)"
  clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
    -fshort-wchar -mno-red-zone -mno-stack-arg-probe -O2 \
    -c "$ROOT/boot/efi/kiosk.c" -o "$EFI_BUILD/kiosk.o"
  lld-link -subsystem:efi_application -nodefaultlib -dll -entry:kiosk_main \
    "$EFI_BUILD/kiosk.o" -out:"$EFI_BUILD/KIOSK.EFI"
  echo "    ok: $(file -b "$EFI_BUILD/KIOSK.EFI" | cut -d, -f1)"
fi

echo "==> 构建 FAT16 ESP (EFI System Partition)"
FAT_IMG="$EFI_BUILD/esp_fat.img"
dd if=/dev/zero of="$FAT_IMG" bs=1M count=32 status=none
mkfs.fat -F 16 -n "DRACO64" "$FAT_IMG" >/dev/null 2>&1
mmd -i "$FAT_IMG" ::/EFI ::/EFI/BOOT ::/EFI/AAROS ::/boot
mcopy -i "$FAT_IMG" "$EFI_BUILD/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
[ -f "$EFI_BUILD/KIOSK.EFI" ] && mcopy -i "$FAT_IMG" "$EFI_BUILD/KIOSK.EFI" ::/EFI/AAROS/KIOSK.EFI
mcopy -i "$FAT_IMG" "$DIST/dracokn64.bin" ::/boot/dracokn64.bin
# HTML 控制面板: bootloader 在 ExitBootServices 前读入并交给内核解析
mcopy -o -i "$FAT_IMG" "$ROOT/web/aaros-control.html" ::/boot/aaros-control.html
# 桌面页 (KIOSK 读 \boot\aaros.html): 单文件版 aaros-terminal.html
if [ -f "$ROOT/web/aaros-terminal.html" ]; then
  mcopy -o -i "$FAT_IMG" "$ROOT/web/aaros-terminal.html" ::/boot/aaros.html
  echo "    已放桌面页 boot/aaros.html ($(stat -c %s "$ROOT/web/aaros-terminal.html") bytes)"
fi
echo "    ESP 内容:"
mdir -i "$FAT_IMG" -/ 2>/dev/null | grep -iE 'BOOTX64|DRACOKN64|AAROS-CONTROL|KIOSK|AAROS   HTM|AAROS\.HTM' || true
cp "$FAT_IMG" "$ISO/boot/efiboot.img"

echo "==> 放置内核到 ISO 主目录 (便于直接访问)"
cp "$DIST/dracokn64.bin" "$ISO/boot/dracokn64.bin"
# 32 位 legacy 内核 (若已用 scripts/build.sh 构建过) 一并带上
if [ -f "$DIST/dracokn.bin" ]; then
  cp "$DIST/dracokn.bin" "$ISO/boot/dracokn32.bin"
  echo "    已附 32 位 legacy 内核 boot/dracokn32.bin"
fi

echo "==> 构建 BIOS El Torito 引导扇区"
nasm -f bin "$ROOT/boot/eltorito.asm" -o "$ISO/boot/eltorito.img"
echo "    ok: $(stat -c %s "$ISO/boot/eltorito.img") bytes"

echo "==> 封装 BIOS + UEFI 双引导 ISO"
xorriso -as mkisofs -R -J \
  -b boot/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
  -eltorito-alt-boot -e boot/efiboot.img -no-emul-boot \
  -isohybrid-gpt-basdat \
  -o "$DIST/DracoKN64.iso" "$ISO" >/dev/null 2>&1
ls -lh "$DIST/DracoKN64.iso"
echo "    ok: DracoKN64.iso"
