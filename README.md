# DracoKN

**Ada × Rust × Assembly 三语言裸机内核 + 最小发行版**

32 位 i386 Multiboot 内核，启动后三语言接力工作，输出到 VGA 文本控制台与
COM1 串口（QEMU `-serial stdio` 可直接看到）。

```
boot.asm (Multiboot 头 / 栈 / 跳转)
   └─ dracokn_init()   ← Rust: VGA + UART 控制台、算术演示
        └─ draco_ada_boot()  ← 汇编外壳（建虚拟寄存器文件）
             └─ dracokn_boot_ada()  ← Ada: 初始化、回调 Rust、调用汇编
                  ├─ draco_mul32()     ← 汇编：硬件乘法
                  └─ dracokn_rust_alive() ← 回到 Rust
```

## 目录

| 路径 | 语言 | 内容 |
|---|---|---|
| `boot/boot.asm` | 汇编 | Multiboot 头、32 位入口、16 KiB 内核栈 |
| `boot/libc.asm` | 汇编 | 端口 I/O、16550 UART、mem\*、Ada/Rust 运行时垫片 |
| `boot/io.asm` | 汇编 | 给 Ada 的端口读写例程 |
| `boot/ada_trampoline.asm` | 汇编 | Ada 直译代码的「虚拟寄存器文件」外壳 |
| `boot/ada_frame.s` | 汇编 | 虚拟寄存器区 |
| `kernel/kernel.asm` | 汇编 | `draco_mul32` / `draco_checksum` 热路径 |
| `kernel/dracokn.rs` | Rust | 控制台、串口、`dracokn_init`、`dracokn_rust_alive` |
| `kernel/dracokn*.adb/.ads` | Ada | 串口驱动、输出原语、内核初始化与演示 |
| `kernel/dracokn_boot.adb` | Ada | 导出给汇编的引导过程 |
| `scripts/build.sh` | Shell | 三语言全量构建 |
| `scripts/x86ify.py` | Python | GNAT(AArch64) 汇编片段 → x86-32 直译器 |
| `scripts/mkiso.sh` | Shell | GRUB 可引导 ISO（发行版镜像）|

## 构建

依赖（Alpine aarch64 沙箱）：

```sh
apk add gcc gcc-gnat nasm binutils-x86_64 qemu-system-x86_64 mtools
# Rust 交叉库: rustup 1.83.0 工具链 + i686-unknown-linux-gnu 目标
```

```sh
make          # = sh scripts/build.sh && sh scripts/mkiso.sh
make run      # qemu-system-x86_64 -kernel dist/dracokn.bin -serial stdio
```

产物：

- `dist/dracokn.bin` — Multiboot 32 位内核（i386 ELF）
- `dist/DracoKN.iso` — GRUB 引导的 DracoKN 发行版镜像

## 设计说明（给后来者）

1. **Ada 后端的转译**：本沙箱的 GNAT 只有 aarch64 后端，因此
   `scripts/x86ify.py` 把 GNAT 输出的 AArch64 汇编片段机械翻译成 x86-32：
   - 使用「虚拟寄存器文件」（VRF）把 x0..x30 映射到固定槽位，避免寄存器分配冲突；
   - 以 `-O0` 生成 Ada 代码，避免 AArch64 后端的 stack-probing 序列；
   - 只覆盖整数指令族（本内核 40+ 种助记符）。
2. **虚拟栈**：Ada 直译代码的栈指针放在 BSS 中的 `vstack`，与内核真实栈隔离。
3. **三语言调用约定**：汇编外壳保存/恢复 `%edi`（VRF 基址），
   Rust 与汇编层保持 cdecl。
4. **已知限制**：Ada 侧的整数格式化（`Dracokn_Sys.Put_Int/Put_Hex`）
   在直译后仍存在栈保护与长度字段不匹配的问题，文本输出尚不稳定；
   Rust 与汇编层的输出完全正确。后续可改为：Ada 侧只负责计算，
   字符串拼接交给汇编层（`draco_uart_puts`）或 Rust。

## 许可证

MIT
