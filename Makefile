# ============================================================
#  DracoKN — Ada × Rust × Assembly 三语言裸机内核
#
#  32 位 (legacy Multiboot):
#    make kernel32 / make iso32 / make run32
#  64 位 (Long Mode, EFI 原生引导) — 推荐:
#    make kernel64 / make iso64 / make run64 / make all64
#  清理: make clean
# ============================================================

.PHONY: all all64 kernel kernel32 kernel64 iso iso32 iso64 run run32 run64 clean

# OVMF 路径 (Ubuntu: /usr/share/OVMF/OVMF_CODE_4M.fd; 沙箱可用 OVMF_CODE/OVMF_VARS 覆盖)
OVMF_CODE ?= /usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS ?= /usr/share/OVMF/OVMF_VARS_4M.fd

# 默认: 64 位
all: all64

all64: kernel64 iso64

# ---- 32 位 legacy ----
kernel32:
	sh scripts/build.sh
iso32:
	sh scripts/mkiso.sh
run32: kernel32
	qemu-system-x86_64 -kernel dist/dracokn.bin -serial stdio -no-reboot

# ---- 64 位 Long Mode ----
kernel64:
	sh x64/build64.sh
iso64: kernel64
	sh x64/mkiso64.sh
run64: iso64
	cp $(OVMF_VARS) /tmp/dracokn64-ovmf.fd
	qemu-system-x86_64 -m 512 \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) \
	  -drive if=pflash,format=raw,file=/tmp/dracokn64-ovmf.fd \
	  -cdrom dist/DracoKN64.iso -nographic -no-reboot

# 兼容旧目标名
kernel: kernel64
iso: iso64
run: run64

clean:
	rm -rf build dist x64/build x64/obj
