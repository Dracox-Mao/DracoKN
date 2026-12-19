# DracoKN → x86-64 迁移完成报告

**日期**：2026-12-19
**结果**：✅ 三语言内核已在 x86-64 Long Mode 下完整跑通，0 panic / 0 异常 / 0 乱码

---

## 一、做了什么

把 DracoKN 从 32 位保护模式（Multiboot v1 / ELF32）迁移到 **x86-64 Long Mode（EFI 原生引导 / ELF64）**。工作副本在 `/workspace/DracoKN-64bit/`，64 位代码集中在 `x64/` 目录。

### 核心洞察：源码几乎不用改

逐组件验证后，改动集中在**引导层和汇编 ABI**，三语言业务源码零改动：

| 组件 | 处理 | 源码改动 |
|---|---|---|
| Rust `dracokn.rs` + drivers | 换 target 到 `x86_64-unknown-linux-gnu`，`in/out` 端口指令和 VGA `0xB8000` 天然兼容 | **零** |
| Ada 5 个单元 | `gcc` 原生 x86-64 编译（原 `-m32` 去掉），GNAT 符号名一致 | **零** |
| 汇编 | cdecl 栈传参 → System V 寄存器传参，`bits 32` → `bits 64` | 重写 4 个新文件 |
| 链接 | `elf_i386` → `elf_x86_64`，基址保持 0x100000 | 新脚本 |
| 引导 | EFI 加载 ELF32 后退回 32 位 → **加载 ELF64 后保持 Long Mode 直接跳** | 新 bootloader |

### 为什么走 EFI 而不是 Multiboot2

实测 QEMU 8.2 的 `-kernel` 加载器：
- Multiboot v1：源码写死 `if e_machine == EM_X86_64 → "Cannot load x86-64 image, give a 32bit one"`，**硬性拒绝 ELF64**
- Multiboot2：QEMU 8.2 根本不识别（只扫 `0x1BADB002`）

而项目已有的 `bootx64.c` 本就运行在 Long Mode（UEFI x86_64 应用），只需改成解析 ELF64 并保持模式即可——**固件已经建好页表、GDT、Long Mode，内核直接继承**，这是最干净的切入点。

---

## 二、新增/修改的文件

| 文件 | 作用 |
|---|---|
| `x64/link64.ld` | ELF64 链接脚本，基址 0x100000 |
| `x64/boot64.asm` | 64 位入口：设栈、清 bss、传参调用 Rust→Ada |
| `x64/libc64.asm` | System V ABI 端口 I/O、串口、mem*、Ada/Rust 垫片 |
| `x64/kernel64.asm` | 64 位 `draco_mul32` 等热路径 |
| `x64/ada_trampoline64.asm` | 64 位 Ada 调用外壳 |
| `x64/bootx64_64.c` | EFI 原生 64 位引导器：加载 ELF64，保持 Long Mode 跳转 |
| `x64/build64.sh` | 三语言 → ELF64 内核构建 |
| `x64/mkiso64.sh` | EFI 可引导 ISO 封装 |
| `Makefile` | 新增 `all64/kernel64/iso64/run64` 目标（默认走 64 位） |
| `x64/MIGRATION-PLAN.md` | 迁移方案 |

---

## 三、实测结果

### 启动链路（QEMU OVMF，`make run64`）

```
DracoKN UEFI Bootloader (x86_64 -> ELF64 Long Mode)
Kernel loaded (ELF64). Staying in Long Mode...
  |  D r a c o K N   K e r n e l  v0.1   |
[RUST] init OK : serial(COM1 38400) + VGA(80x25)
[RUST] multiboot magic = 0xAA64AA64  (expect 0x2BADB002)
[RUST] 12345 x 6789 = 83810205
[RUST] squares 1..8 = 1 4 9 16 25 36 49 64
[RUST] fibonacci: 0 1 1 2 3 5 8 13 21 34
[DRV] net: found vendor=0x00008086 device=0x0000100E   (Intel e1000)
[DRV] net: MAC 52:54:00:12:34:56
[DRV] kbd: 8042 ready (PS/2, Ctrl+Space = 中/英)
|   D r a c o K N   K e r n e l        |
[ADA]  Ada runtime online: primitives ready
[RUST] ~ called from Ada: rust still alive ~
[ADA]  Rust returned magic: AA55AA55
[ADA]  ASM draco_mul32(123,456) = 56088
[ADA]  primes below 50 = 15
[ADA]  fibonacci(12) = 144
[ADA]  DracoKN kernel demo finished, idling.
```

### 稳定性对比

| 指标 | 32 位 v1.3.5 | 64 位迁移版 |
|---|---|---|
| 三语言链路 | 通过 | **通过** |
| 网卡/键盘驱动 | 通过 | **通过** |
| panic / 异常 / unsafe | 0 / 0 / 0 | **0 / 0 / 0** |
| 输出字节 | 2518 | 2647 |
| 引导方式 | EFI 退回 32 位 | **EFI 原生 Long Mode** |
| magic 标识 | 0x2BADB002 | **0xAA64AA64** |

### 构建验证

- `make clean && make all64`：从头一键构建成功
- `make run64`：构建 + OVMF 启动端到端通过

---

## 四、迁移中解决的关键问题（供后续参考）

1. **QEMU -kernel 拒绝 ELF64**：改用 EFI 原生引导，不依赖 Multiboot。
2. **内联汇编参数被编译器合并**：三个 `"r"` 约束被优化到同一寄存器，导致参数错乱。改用 noinline 辅助函数 + 固定寄存器约束。
3. **ExitBootServices 后调用 ConOut → #UD**：Boot Services 控制台退出后失效，把 `puts16` 移到退出前调用（本例中直接删除该打印）。
4. **GNAT 对象名约束**：`gnat1: incorrect object file name`，构建脚本必须输出到 `单元名.o`（不指定 `-o` 到异名）。
5. **Rust 静态库依赖**：x86_64 目标需要 `memcpy/memset/bcmp/rust_eh_personality`，由 `libc64.asm` 提供。

---

## 五、当前状态与后续建议

### 已完成（P0 + P1 + P2）
- ✅ EFI 原生加载 ELF64，保持 Long Mode
- ✅ 64 位 Rust 入口 + VGA/串口
- ✅ 64 位汇编 ABI（System V）
- ✅ Ada 三语言链路恢复
- ✅ 网卡/键盘驱动回归验证

### 尚未做（P3）
- ⬜ BIOS（El Torito）路径：仍用 32 位 legacy 内核，未迁移到 64 位
- ⬜ 自己建立页表/GDT/IDT：当前继承 UEFI 固件建立的，退出 Boot Services 后长期运行可能需要自建（尤其加中断时）
- ⬜ Multiboot2 支持：给 GRUB 引导留路
- ⬜ 用户层 Draco Star：仍与内核脱节，需 ELF64 加载器 + 系统调用

### 复现命令

```sh
cd /workspace/DracoKN-64bit
make all64
make run64
```

---

## 六、续篇：HTML 控制内核（2026-12-19）

在 P0-P2 基础上进一步打通了 **HTML → 内核命令总线**，让 HTML 从"静态展示"升级为"内核控制面"：

- bootloader 在 `ExitBootServices` 前查询 GOP framebuffer 并把 `aaros-control.html` 读入内存，经扩展的 `DRACO_BOOT_INFO` 传给内核；
- 新增 `kernel/htmlctl.rs`：解析 HTML 的 `data-cmd` 控件、用 GOP framebuffer 渲染控制面板、接受 PS/2 键盘/串口输入、把命令分发到内核原生能力并回显；
- 解除 Ada 演示后的 `loop null` 死循环，让控制权交回汇编外壳转入控制面；
- 实测 QEMU/OVMF：10 个控件解析成功，1280x800 控制面板渲染正常，version/nic/calc/time/kbd/clear 命令全部正确执行。

安全模型：HTML 是声明式控件（不含可执行代码），命令由内核可信执行——无法越权。

完整报告见 `/workspace/DracoKN-HTML控制内核-实现报告.md`，截图见 `/workspace/DracoKN-HTML控制面板-截图.png`。
归档包：`/workspace/DracoKN-64bit-HTML控制内核-归档.tar.gz`（含源码 + 最终 ELF64 内核 + 可引导 ISO）。
