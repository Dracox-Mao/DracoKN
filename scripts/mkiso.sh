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

  # ---- 构建标准 ESP（FAT16 + MBR 分区表，更兼容 OVMF/真机）----
  # 大小 8 MiB：既能装下 EFI + 内核，又足够小
  ESP_BYTES=8388608
  ESP_LBA_SECTORS=16384          # 8 MiB / 512
  PART_START=2048                # 1 MiB 对齐
  FAT_IMG="$EFI_BUILD/esp_fat.img"

  dd if=/dev/zero of="$FAT_IMG" bs=512 count=$((ESP_LBA_SECTORS - PART_START)) >/dev/null 2>&1
  mkdosfs -F 16 -n "DRACO_EFI" "$FAT_IMG" >/dev/null 2>&1
  mmd -i "$FAT_IMG" ::/EFI ::/EFI/BOOT ::/EFI/AAROS ::/boot
  mcopy -i "$FAT_IMG" "$EFI_BUILD/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
  [ -f "$EFI_BUILD/KIOSK.EFI" ] && mcopy -i "$FAT_IMG" "$EFI_BUILD/KIOSK.EFI" ::/EFI/AAROS/KIOSK.EFI
  mcopy -i "$FAT_IMG" "$DIST/dracokn.bin" ::/boot/dracokn.bin
  [ -f "$ISO/web/aaros-terminal.html" ] && mcopy -i "$FAT_IMG" "$ISO/web/aaros-terminal.html" ::/boot/aaros.html
  [ -f "$ISO/web/aaros-dillo.html" ] && mcopy -i "$FAT_IMG" "$ISO/web/aaros-dillo.html" ::/boot/aaros-lite.html
  [ -f "$ISO/boot/aaros-desktop.sh" ] && mcopy -i "$FAT_IMG" "$ISO/boot/aaros-desktop.sh" ::/boot/aaros-desktop.sh

  # 拼装 MBR + 分区
  dd if=/dev/zero of="$ISO/boot/efiboot.img" bs=512 count=$ESP_LBA_SECTORS >/dev/null 2>&1
  dd if="$FAT_IMG" of="$ISO/boot/efiboot.img" bs=512 seek=$PART_START conv=notrunc >/dev/null 2>&1

  # 写一个最小 MBR 分区表（一个 EFI System 分区，类型 0xEF）
  python3 - "$ISO/boot/efiboot.img" $PART_START $((ESP_LBA_SECTORS - PART_START)) <<'PY'
import struct, sys
img, start, count = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
with open(img, "r+b") as f:
    mbr = bytearray(512)
    # 启动代码：打印提示后停机
    code = bytes([
        0xFA, 0x31, 0xC0, 0x8E, 0xD8,        # cli; xor ax,ax; mov ds,ax
        0xBE, 0x10, 0x7C,                     # mov si, msg
    ])
    mbr[0:len(code)] = code
    # 分区表 4 项，取第一项
    ent = struct.pack("<B3sB3sII", 0x80, b"\x00\x02\x00", 0xEF,
                      b"\xFE\xFF\xFF", start, count)
    mbr[446:446+16] = ent
    mbr[510:512] = b"\x55\xAA"
    # 提示串放在 0x7C10
    mbr[0x10:0x10+8] = b"EFI-ESP\n"
    f.write(mbr)
print("MBR 分区表已写入")
PY

  cp "$ISO/boot/efiboot.img" "$EFI_BUILD/efiboot.img" 2>/dev/null || true
fi

if command -v xorriso >/dev/null 2>&1; then
  xorriso -as mkisofs -R -J \
    -b boot/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    -eltorito-alt-boot -e boot/efiboot.img -no-emul-boot \
    -isohybrid-gpt-basdat \
    -o "$DIST/DracoKN.iso" "$ISO" >/dev/null 2>&1
fi
ls -lh "$DIST/DracoKN.iso" 2>/dev/null || echo "  (xorriso unavailable)"
