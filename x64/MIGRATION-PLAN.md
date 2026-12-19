# DracoKN → x86-64 迁移方案（Long Mode）

## 1. 为什么这样迁移

对现有代码做了逐组件验证，结论是：**三语言源码几乎不用改，改动集中在引导层和汇编 ABI**。

| 组件 | 32 位现状 | 64 位处理 | 源码改动 |
|---|---|---|---|
| Rust `dracokn.rs` + drivers | `i686` target，端口 I/O 内联汇编 | x86_64 下 `in/out` 指令、VGA `0xB8000` 完全兼容 | **零改动**（仅换 target） |
| Ada 5 个单元 | `gcc -m32` 原生编译 | `gcc`（原生 x86-64）原生编译，实测 5/5 通过 | **零改动** |
| 汇编 `libc.asm`/`io.asm`/`kernel.asm`/trampoline | cdecl 栈传参，`bits 32` | System V AMD64 寄存器传参，`bits 64` | **重写**（新文件） |
| 链接脚本 `link.ld` | `elf_i386`，基址 0x100000 | `elf_x86_64`，基址 0x100000 | 新文件 |
| 引导 | Multiboot v1 (ELF32) + EFI 退回 32 位 | **EFI 原生 64 位**：加载 ELF64 后保持 Long Mode 直接跳转 | 改 `bootx64.c` |

## 2. 关键约束（实测得出）

1. **QEMU 8.2 的 `-kernel` 走 Multiboot v1 时硬性拒绝 ELF64**
   - 源码 `hw/i386/multiboot.c` 明确写死：`if e_machine == EM_X86_64 → "Cannot load x86-64 image, give a 32bit one"`
   - 它也不识别 Multiboot2（只扫 `0x1BADB002`）
   - **结论**：64 位内核不能靠 `qemu -kernel` 引导，必须走 EFI/OVMF
2. **EFI bootloader (`bootx64.c`) 本身运行在 Long Mode**（UEFI x86_64 应用）
   - 现有代码加载 ELF32 后，用 trampoline 清 PG/LME/PAE 退回 32 位
   - 迁移版：改解析 ELF64 头，加载 PT_LOAD 段，**不再退回**，直接跳 64 位入口
3. **ABI 从 cdecl → System V AMD64**
   - 参数：`rdi, rsi, rdx, rcx, r8, r9`；返回：`rax`
   - `dracokn_init(magic, mbi)` → `rdi=magic, rsi=mbi`
   - `draco_uart_puts(p, n)` → `rdi=p, rsi=n`
   - `draco_mul32(a, b)` → `edi=a, esi=b`
   - 栈需 16 字节对齐；调用前 `call` 会压返回地址，入口保持对齐

## 3. 内存布局（EFI 路径）

```
0x0000_0000 .. 0x0009_FC00   传统区
0x0000_8000                  EFI 侧临时 GDT/trampoline（32位路径遗留，64位可不用）
0x0010_0000 (1 MiB)          dracokn64 加载基址（ELF64 PT_LOAD paddr）
                             ├─ .multiboot(保留占位) / .text / .rodata / .data
                             └─ .bss (栈 + 页表 + 全局)
```

Long Mode 由 UEFI 固件已经建立（Paging + IA32_EFER.LME + 64 位 GDT），内核**直接继承**，无需自己再切模式——这是 EFI 路径最大的简化。

## 4. 分阶段实施

- **P0（本次）**： EFI 原生加载 ELF64 → 64 位 Rust 入口打印横幅 → 验证 Long Mode
- **P1**： 64 位汇编 ABI 适配（libc/kernel/trampoline）→ Ada 三语言链路恢复
- **P2**： 驱动层（nic/kbd）回归验证
- **P3**： ISO 双引导集成（UEFI 用 64 位内核，BIOS 保留 32 位 legacy）

## 5. 验证方式

```sh
# EFI/OVMF 引导 64 位内核
qemu-system-x86_64 -m 512 \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file=/tmp/ovmf.fd \
  -cdrom dist/DracoKN64.iso -nographic -no-reboot
```

成功标志：串口输出 `[RUST] ...` + `[ADA] ...` 且 `CPU` 报告 Long Mode（通过读取 `IA32_EFER.LMA` 或打印 64 位指针宽度证明）。
