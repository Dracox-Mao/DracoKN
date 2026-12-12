# ============================================================
#  DracoKN — Ada × Rust × Assembly 三语言裸机内核
#  构建:  make        内核 + ISO
#  运行:  make run    QEMU 串口直出
#  清理:  make clean
# ============================================================

.PHONY: all kernel iso run clean

all: kernel iso

kernel:
	sh scripts/build.sh

iso:
	sh scripts/mkiso.sh

run: kernel
	qemu-system-x86_64 -kernel dist/dracokn.bin -serial stdio -no-reboot

clean:
	rm -rf build dist
