#!/bin/sh
# DracoKN ISO builder (ISO9660 + El Torito, no GRUB needed)
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
ISO="$DIST/iso"
mkdir -p "$ISO/boot" "$DIST"
cp "$DIST/dracokn.bin" "$ISO/boot/dracokn.bin"
nasm -f bin "$ROOT/boot/eltorito.asm" -o "$ISO/boot/eltorito.img"
if command -v xorriso >/dev/null 2>&1; then
  xorriso -as mkisofs -R -J -b boot/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table -o "$DIST/DracoKN.iso" "$ISO" >/dev/null 2>&1 || true
fi
ls -lh "$DIST/DracoKN.iso" 2>/dev/null || echo "  (xorriso unavailable)"
