#!/bin/sh
# DracoKN ISO builder (BIOS El Torito + UEFI Dual-Boot ISO9660)
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
ISO="$DIST/iso"
EFI_BUILD="$ROOT/build/efi"
mkdir -p "$ISO/boot" "$ISO/EFI/BOOT" "$ISO/repo" "$ISO/var" "$DIST" "$EFI_BUILD"

cp "$DIST/dracokn.bin" "$ISO/boot/dracokn.bin"
cp "$ROOT/README.md" "$ISO/README.md"
[ -d "$ROOT/repo" ] && cp -r "$ROOT/repo/." "$ISO/repo/"

# 启动会话脚本（图形桌面 / 纯 CLI 二选一）
[ -f "$ROOT/scripts/aaros-desktop.sh" ] && cp "$ROOT/scripts/aaros-desktop.sh" "$ISO/boot/aaros-desktop.sh"

# 打包 AAROS 终端模拟器（纯前端 HTML 版）
if [ -d "$ROOT/web" ]; then
  mkdir -p "$ISO/web"
  cp -r "$ROOT/web/." "$ISO/web/"
fi

# 打包 Draco Star 命令集 (ru / dra / ruto / 48 个 2 字母命令) 作为发行版用户层
if [ -d "$ROOT/dracostar" ]; then
  mkdir -p "$ISO/var/dracostar"
  cp -r "$ROOT/dracostar/bin" "$ROOT/dracostar/lib" "$ROOT/dracostar/etc" \
        "$ROOT/dracostar/repo" "$ISO/var/dracostar/"
  chmod -R +x "$ISO/var/dracostar/bin" 2>/dev/null || true
fi

nasm -f bin "$ROOT/boot/eltorito.asm" -o "$ISO/boot/eltorito.img"

# Build UEFI x86_64 bootloader (BOOTX64.EFI) + FAT12/16 ESP image
if command -v clang >/dev/null 2>&1 && command -v lld-link >/dev/null 2>&1; then
  clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
    -fshort-wchar -mno-red-zone -mno-stack-arg-probe -O2 \
    -c "$ROOT/boot/efi/bootx64.c" -o "$EFI_BUILD/bootx64.o"
  clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
    -fshort-wchar -mno-red-zone -mno-stack-arg-probe -O2 \
    -c "$ROOT/boot/efi/desktop.c" -o "$EFI_BUILD/desktop.o"
  lld-link -subsystem:efi_application -nodefaultlib -dll -entry:efi_main \
    "$EFI_BUILD/desktop.o" "$EFI_BUILD/bootx64.o" -out:"$EFI_BUILD/BOOTX64.EFI"
  # 可选的 kiosk 图形外壳 (desktop.c 会优先尝试加载它)
  clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
    -fshort-wchar -mno-red-zone -mno-stack-arg-probe -O2 \
    -c "$ROOT/boot/efi/kiosk.c" -o "$EFI_BUILD/kiosk.o"
  lld-link -subsystem:efi_application -nodefaultlib -dll -entry:kiosk_main \
    "$EFI_BUILD/kiosk.o" -out:"$EFI_BUILD/KIOSK.EFI"
  cp "$EFI_BUILD/BOOTX64.EFI" "$ISO/EFI/BOOT/BOOTX64.EFI"
  [ -f "$EFI_BUILD/KIOSK.EFI" ] && { mkdir -p "$ISO/EFI/AAROS"; cp "$EFI_BUILD/KIOSK.EFI" "$ISO/EFI/AAROS/KIOSK.EFI"; }

  # Create 2.88 MiB FAT ESP image (efiboot.img) for El Torito UEFI boot
  dd if=/dev/zero of="$ISO/boot/efiboot.img" bs=1024 count=2880 >/dev/null 2>&1
  mkdosfs -F 12 -n "DRACO_EFI" "$ISO/boot/efiboot.img" >/dev/null 2>&1
  mmd -i "$ISO/boot/efiboot.img" ::/EFI ::/EFI/BOOT ::/EFI/AAROS ::/boot
  mcopy -i "$ISO/boot/efiboot.img" "$EFI_BUILD/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
  [ -f "$EFI_BUILD/KIOSK.EFI" ] && mcopy -i "$ISO/boot/efiboot.img" "$EFI_BUILD/KIOSK.EFI" ::/EFI/AAROS/KIOSK.EFI
  mcopy -i "$ISO/boot/efiboot.img" "$DIST/dracokn.bin" ::/boot/dracokn.bin
  # 桌面 UI 与启动脚本随 ESP 一起分发，供 kiosk 外壳直接读取
  [ -f "$ISO/web/aaros-terminal.html" ] && mcopy -i "$ISO/boot/efiboot.img" "$ISO/web/aaros-terminal.html" ::/boot/aaros.html
  [ -f "$ISO/web/aaros-dillo.html" ] && mcopy -i "$ISO/boot/efiboot.img" "$ISO/web/aaros-dillo.html" ::/boot/aaros-lite.html
  [ -f "$ISO/boot/aaros-desktop.sh" ] && mcopy -i "$ISO/boot/efiboot.img" "$ISO/boot/aaros-desktop.sh" ::/boot/aaros-desktop.sh
fi

if command -v xorriso >/dev/null 2>&1; then
  xorriso -as mkisofs -R -J \
    -b boot/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    -eltorito-alt-boot -e boot/efiboot.img -no-emul-boot \
    -isohybrid-gpt-basdat \
    -o "$DIST/DracoKN.iso" "$ISO" >/dev/null 2>&1
fi
ls -lh "$DIST/DracoKN.iso" 2>/dev/null || echo "  (xorriso unavailable)"
