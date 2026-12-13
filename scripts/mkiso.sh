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
# 发行版版本说明 / Release Notes（随镜像分发）
for f in "$ROOT"/RELEASE-v*.md; do
  [ -f "$f" ] && cp "$f" "$ISO/"
done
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

  # ---- 构建 UEFI ESP：纯 FAT16 superfloppy（不加 MBR，OVMF 最省心）----
  # 实测结论：带 MBR 分区表的 ESP 会让 OVMF 报 "Not Found"；
  #           纯 FAT16 整盘镜像（superfloppy）可被 El Torito UEFI 直接加载。
  ESP_MB=32
  ESP_SECTORS=$((ESP_MB * 2048))
  FAT_IMG="$EFI_BUILD/esp_fat.img"

  # !! BusyBox 的 mkdosfs 只支持 FAT32 且忽略 -F，必须用 dosfstools 的 mkfs.fat
  MKFS_FAT=""
  for c in /sbin/mkfs.fat /usr/sbin/mkfs.fat; do
    [ -x "$c" ] && MKFS_FAT="$c" && break
  done
  if [ -z "$MKFS_FAT" ]; then
    echo "  !! 未找到 mkfs.fat（apk add dosfstools），ESP 不可用" >&2
  else
    dd if=/dev/zero of="$FAT_IMG" bs=512 count=$ESP_SECTORS >/dev/null 2>&1
    "$MKFS_FAT" -F 16 -n "DRACO_EFI" "$FAT_IMG" >/dev/null 2>&1
    mmd -i "$FAT_IMG" ::/EFI ::/EFI/BOOT ::/EFI/AAROS ::/boot
    mcopy -i "$FAT_IMG" "$EFI_BUILD/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
    [ -f "$EFI_BUILD/KIOSK.EFI" ] && mcopy -i "$FAT_IMG" "$EFI_BUILD/KIOSK.EFI" ::/EFI/AAROS/KIOSK.EFI
    mcopy -i "$FAT_IMG" "$DIST/dracokn.bin" ::/boot/dracokn.bin
    [ -f "$ISO/web/aaros-terminal.html" ] && mcopy -i "$FAT_IMG" "$ISO/web/aaros-terminal.html" ::/boot/aaros.html
    [ -f "$ISO/web/aaros-dillo.html" ] && mcopy -i "$FAT_IMG" "$ISO/web/aaros-dillo.html" ::/boot/aaros-lite.html
    [ -f "$ISO/boot/aaros-desktop.sh" ] && mcopy -i "$FAT_IMG" "$ISO/boot/aaros-desktop.sh" ::/boot/aaros-desktop.sh
    cp "$FAT_IMG" "$ISO/boot/efiboot.img"

    # 校验：文件系统类型 + 簇数
    python3 - "$ISO/boot/efiboot.img" <<'PY'
import struct, sys
d = open(sys.argv[1], "rb").read(512)
fstype = "FAT32" if d[0x52:0x57] == b"FAT32" else ("FAT16" if d[0x36:0x3B] == b"FAT16" else ("FAT12" if d[0x36:0x3B] == b"FAT12" else "?"))
total = struct.unpack("<H", d[19:21])[0] or struct.unpack("<I", d[32:36])[0]
spc = d[13] or 1
print("  ESP: %s  sectors/cluster=%d clusters=%d" % (fstype, spc, total // spc))
if fstype == "FAT32" and total // spc < 65525:
    sys.stderr.write("  !! FAT32 簇数不足 65525，OVMF 会拒绝挂载\n")
PY
    mdir -i "$ISO/boot/efiboot.img" ::/EFI/BOOT 2>/dev/null | grep -q BOOTX64 && \
      echo "  ESP 校验: BOOTX64.EFI 可读 OK" || echo "  !! ESP 校验失败"
  fi
fi

if command -v xorriso >/dev/null 2>&1; then
  xorriso -as mkisofs -R -J \
    -b boot/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    -eltorito-alt-boot -e boot/efiboot.img -no-emul-boot \
    -isohybrid-gpt-basdat \
    -o "$DIST/DracoKN.iso" "$ISO" >/dev/null 2>&1
fi
ls -lh "$DIST/DracoKN.iso" 2>/dev/null || echo "  (xorriso unavailable)"
