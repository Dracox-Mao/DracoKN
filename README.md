# DracoKN

<p align="center">
  <strong>AAROS — Ada × Assembly × Rust Experimental OS Distribution (Powered by DracoKN Kernel)</strong><br>
  <em>An experimental 32-bit i386 Multiboot kernel (DracoKN) & distribution (AAROS) exploring cross-language collaboration, static ISA translation (VRF), and high-assurance OS architecture.</em>
</p>

<p align="center">
  <a href="#english">English</a> • <a href="#简体中文">简体中文</a>
</p>

---

<a name="english"></a>

> ⚠️ **Boot Notes (v1.3.3)**
> - ✅ **Recommended**: `qemu-system-x86_64 -kernel dist/dracokn.bin` — boots the kernel directly
> - ⚠️ **ISO (BIOS)**: the El Torito sector is informational — it prints a banner and halts, it does **not** load the kernel
> - ⚠️ **ISO (UEFI)**: `BOOTX64.EFI` builds as valid PE32+ but has not been end-to-end verified on real UEFI hardware
> - ✅ **v1.3.3**: Ada is now compiled **natively with `gcc -m32`**; the VRF translation path is bypassed and the Ada stage runs cleanly (see below)
>
> **v1.3.3 主要变化 / Highlights**
> - 🎯 **Ada 阶段不再崩溃**：改用原生 `gcc -m32` 编译 Ada，绕过 `x86ify.py` / VRF 直译。
>   2026-12-13 x86 真机窗口实测：串口输出 77 行纯文本、零乱码、零 panic，
>   `Put_Int` / `Put_Hex` 输出全部正确（`AA55AA55` / `56088` / `15` / `144`）。
> - 🔬 **故障已定位**：SDK 附带旧版（VRF 直译）在真机可稳定复现
>   `ptr::write_volatile` panic + 串口二进制乱码，位置精确落在 `call draco_ada_boot` 之后。
> - ⚙️ `scripts/build.sh` 新增 `NATIVE=1`（默认）分支；`NATIVE=0` 保留旧沙箱直译路径作回退。
> - 🛠️ **2026-12-19 回归修复**：沙箱（无 `gcc -m32`）请用 `NATIVE=2` —— 下载 i386 `gcc-gnat` 的 `gnat1`、
>   `qemu-i386 gnat1` 直接产出 i386 汇编（`scripts/i386gnat/`），等价于 NATIVE=1。`NATIVE=0`（x86ify/VRF）
>   在 GCC 14 下不可用：trampoline 是 NATIVE=1 薄壳、缺 `%edi` VRF 基址 → 直译代码写乱地址 → Ada panic。
> - 📋 详见 `PROGRESS.md` 的「2026-12-13 · x86 真机窗口」章节。

## 🧩 Drivers & UEFI Desktop (2026-12-19)

- **NIC driver** (`kernel/drivers/nic.rs`): PCI `0xCF8/0xCFC` scan → e1000 / RTL8139 / NE2000;
  reads MAC from e1000 BAR0 `0x5400/0x5404` (QEMU `-net` shows `52:54:00:12:34:56`).
- **Keyboard driver** (`kernel/drivers/kbd.rs`): PS/2 8042 scancode Set 1, Shift/CapsLock,
  `Ctrl+Space` 中/英 toggle, GBK 中文布局表 (32 entries).
- **UEFI KIOSK** (`boot/efi/kiosk.c`): reads `\boot\aaros.html` from the ESP, strips
  script/style/tags, draws 8x8 bitmap text (CJK as blocks) into the GOP framebuffer.
- `boot/efi/desktop.c` loads `\EFI\AAROS\KIOSK.EFI` from a memory buffer (SourceBuffer).

Serial output sample:

```
[DRV] net: found vendor=0x00008086 device=0x0000100E
[DRV] net: MAC 0x00000052:0x00000054:0x00000000:0x00000012:0x00000034:0x00000056
[DRV] kbd: 8042 ready (PS/2, Ctrl+Space = 中/英)
[DRV] kbd: 中文布局示例 ni->你  hao->好
```

## ⚠️ v1.4.3 — 实机键盘扫描码集修复 + PS/2 鼠标驱动 + 硬件信息 + 三主题（2026-12-21 · prerelease）

- **Real-hardware keyboard fix**: `draco_kbd_init()` now probes the active scancode set (`0xF0 0x00`),
  forces **Set 1** (`0xF0 0x01`) when possible, and falls back to a Set-2 normaliser
  (`normalize_scancode`) for keyboards that refuse the switch. Previously `poll_input()` decoded
  **Set 1 only** while bare-metal BIOS/UEFI firmware typically leaves the keyboard in **Set 2** —
  so digits `1–9`, `W/S`, `Enter` and `T` did nothing on real machines although QEMU worked.
  `poll_input()` also handles the `E0` (extended) and `F0` (Set-2 break) prefixes now.
- **PS/2 mouse driver (new `kernel/drivers/mouse.rs`)**: 8042 aux-port init → reset → `0xF4`
  streaming; polling packet parser (`0x64` bit5 selects mouse bytes) → cursor, left-click
  rising edge. The kernel desktop draws a classic arrow and **left-clicking a control row runs
  its command**. `poll_input()` skips mouse bytes (`0x64` bit5) so packets never reach the
  keyboard decoder.
- **Hardware enumeration (new `kernel/drivers/hw.rs`)**: CPUID vendor/family/model/cores,
  CMOS conventional+extended memory, ATA channel presence, GOP framebuffer, NIC/MAC, RTC.
  New kernel commands `hwinfo` / `cpu` print a full `[HWINFO]` report on the serial port.
- **Three themes** (`theme` command or the `◐` pill in the HTML desktop): deep ocean (default) /
  sakura pink / pure white. Kernel palette + `web/style.css` variables (`body[data-theme=...]`).
- Builds: 32-bit `dracokn.bin` 1,071,572 B (check-serial **OK 58 lines**), `DracoKN.iso` 36,175,872 B;
  64-bit `dracokn64.bin` 1,278,856 B, `DracoKN64.iso` 36,288,512 B.
- QEMU/OVMF (64-bit ISO): `[KBD] scanset=1`, `[MOUSE] init=1`, theme switch → sakura, 0 panic.

## ⚠️ v1.4.2 — status ambient lights + **32-bit deprecation notice** (2026-12-20 · prerelease)

- HTML desktop: window lights are now **status lights** — green = ready, **yellow = running** (blinks),
  **red = error** (`data-state="idle"|"busy"|"err"` in `web/index.html` / `style.css` / `app.js`).
- **v1.5.0 will drop 32-bit (i386) support for good.** 64-bit Long Mode (x86-64) is the mainline;
  `v1.4.x` remains the last line carrying the i386 kernel + 32-bit ISO.

## 🖥️ v1.4.1 — UEFI desktop (KIOSK) + 思源黑体中文 + 美化 HTML 桌面（2026-12-20 · experimental）

- **32 位与 64 位 ISO 都带桌面**：`BOOTX64.EFI` 先 `LoadImage/StartImage` 启动
  `\EFI\AAROS\KIOSK.EFI`（UEFI framebuffer 桌面渲染器），按任意键退出后**回落内核**
  （64 位 → ELF64 Long Mode + HTML 控制面；32 位 → i386 内核）。
- **KIOSK 桌面重绘**：渐变背景 + 星点 + 天龙座连线、顶部面板（菜单 终端·内核·包·星座 /
  架构 pill / 身份 pill / 时钟）、圆角发光窗（信号灯 / 路径）、右侧系统 / 快捷 / 状态三张卡片、
  底部 Dock —— 中文字块全部是**思源黑体（Noto Sans CJK SC）16×16 点阵**（`boot/efi/kiosk_cjk.h`，
  6863 字：ASCII + GB2312 常用汉字），`tools/gen_kiosk_cjk.py` 从系统字体栅格化生成。
- **HTML 桌面美化**（浏览器 / WebKit kiosk）：星空 canvas + 天龙座、玻璃拟态卡片、顶栏时钟、
  可点菜单、纯 ASCII 框 banner + 进度条；`scripts/build_terminal.py` 把 `web/` 源合成单文件
  `web/aaros-terminal.html`（= ISO 的 `\boot\aaros.html`）。
- 资产：`DracoKN64.iso`（64 位 + KIOSK）、`DracoKN.iso`（32 位 + KIOSK）、`dracokn64.bin`、`dracokn.bin`。

## 🚀 v1.4.0 — x86-64 Long Mode + HTML control surface (2026-12-19)

- **64-bit kernel (`x64/`)**: ELF64 at `0x100000`, entered directly from UEFI while still in
  Long Mode (`x64/bootx64_64.c` loads `\boot\dracokn64.bin`, no mode switch).
  Rust (`no_std`, `x86_64-unknown-none`) → Ada (native x86-64 GNAT) → Assembly (System V AMD64 ABI).
- **HTML → kernel command bus** (`kernel/htmlctl.rs`): the bootloader reads
  `\boot\aaros-control.html` before `ExitBootServices`, hands GOP framebuffer + HTML buffer to the
  kernel via `DRACO_BOOT_INFO`; the kernel parses `data-cmd` / `data-label` declarations, paints a
  1280×800 control panel on the GOP framebuffer, and dispatches commands (`version`, `nic`, `calc`,
  `time`, `kbd`, `mem`, `thanks`, `clear`, `help`, `halt`) from PS/2 or serial input.
  HTML is a **declarative** control surface (no executable code); the kernel is the trusted executor.
- **Build**: `make all64` (`sh x64/build64.sh` + `sh x64/mkiso64.sh`). In the Alpine aarch64 sandbox
  `build64.sh` auto-selects `NATIVE=2`: an x86_64 `gnat1` runs under `qemu-x86_64`
  (`scripts/x64gnat/get-x64gnat.sh` installs it) and Rust uses the `x86_64-unknown-none` sysroot.
- **ISO**: `dist/DracoKN64.iso` is BIOS + UEFI dual-boot (El Torito banner + `efiboot.img`),
  and also ships the 32-bit legacy kernel at `boot/dracokn32.bin`.
- **Verified in QEMU/OVMF**: Ada stage output (`AA55AA55` / `56088` / `15` / `144`), 10 `data-cmd`
  controls parsed, `version`/`nic`/`calc`/`time`/`kbd`/`mem` executed, 0 panics.

## 📖 Overview

**DracoKN** is the 32-bit i386 Multiboot bare-metal kernel (`load address: 0x00100000`) powering **AAROS** (*Ada × Assembly × Rust OS*), an experimental minimal bootable distribution (`DracoKN.iso`). Since v1.4.0 the mainline kernel also runs in **x86-64 Long Mode** (`dist/dracokn64.bin`, `dist/DracoKN64.iso`). Rather than relying on a single systems language, DracoKN orchestrates **Assembly**, **Rust (`no_std`)**, and **Ada** in a sequential relay boot flow—outputting diagnostics to both the **80×25 16-color VGA text console** and **COM1 16550 UART serial port** (plus QEMU/Bochs `0xE9` debug port).

Beyond being a polyglot kernel experiment, DracoKN solves a unique toolchain constraint: building an x86-32 Ada kernel inside an **Alpine Linux AArch64** sandbox where the native `gcc-gnat` compiler only targets AArch64. To bridge this gap, DracoKN introduces `x86ify.py` and a **Virtual Register File (VRF)** execution model that statically translates GNAT-emitted AArch64 assembly into runnable x86-32 machine code.

---

## ⚙️ Architecture & Boot Flow

### Three-Language Relay

```text
boot/boot.asm (_start: Multiboot header 0x1BADB002, 16 KiB stack)
  │
  ├─► kernel/dracokn.rs :: dracokn_init(magic, mbi)        [Rust no_std]
  │     • Initializes VGA (0xB8000) & COM1 UART (38400 baud)
  │     • Verifies Multiboot magic (0x2BADB002) & MBI pointer
  │     • Runs arithmetic, squares, and Fibonacci demos
  │
  └─► boot/ada_trampoline.asm :: draco_ada_boot()          [Assembly trampoline]
        • Allocates 0x200-byte VRF on stack (%edi = VRF base)
        • Maps V32 (sp) to isolated 64 KiB .bss vstack
        │
        └─► kernel/dracokn_boot.adb :: dracokn_boot_ada()  [Ada]
              └─► kernel/dracokn_init.adb :: DracoKN_Init
                    ├─► boot/libc.asm :: draco_serial_init()    [Assembly]
                    ├─► kernel/dracokn.rs :: dracokn_rust_alive() [Rust callback -> 0xAA55AA55]
                    ├─► kernel/kernel.asm :: draco_mul32(123, 456) [Assembly hot-path]
                    └─► Ada native prime-counting & Fibonacci loops
```

### Repository Layout

| Path | Language | Role |
|---|---|---|
| `boot/boot.asm` | Assembly (NASM) | Multiboot header, 32-bit `_start` entry, 16 KiB kernel stack |
| `boot/libc.asm` | Assembly (NASM) | Port I/O (`draco_outb`/`inb`), 16550 UART, `mem*`, GNAT/Rust runtime shims |
| `boot/io.asm` | Assembly (NASM) | Port I/O wrappers exported to Ada |
| `boot/ada_trampoline.asm` | Assembly (NASM) | VRF trampoline (`draco_ada_boot`), 64 KiB `vstack`, `__stack_chk_fail` hook |
| `boot/ada_frame.s` | Assembly | Virtual register frame definitions |
| `boot/eltorito.asm` | Assembly (NASM) | 512-byte El Torito 16-bit real-mode CD boot sector |
| `boot/link.ld` | Linker Script | ELF32 layout anchored at `0x00100000` |
| `kernel/kernel.asm` | Assembly (NASM) | Hot-path primitives: `draco_mul32`, `draco_checksum`, `draco_halt` |
| `kernel/dracokn.rs` | Rust (`no_std`) | VGA/UART console driver, `dracokn_init`, `dracokn_rust_alive`, panic handler |
| `kernel/dracokn_*.adb/.ads` | Ada 2012 | `Dracokn_Boot`, `Dracokn_Init`, `Dracokn_Serial`, `Dracokn_Sys`, `Dracokn_Main` |
| `scripts/build.sh` | Shell | End-to-end tri-language cross-build pipeline |
| `scripts/x86ify.py` | Python 3 | Static AArch64-to-x86-32 assembly translator (VRF model) |
| `scripts/mkiso.sh` | Shell | ISO9660 + El Torito image packager (`xorriso`) |

---

## 🔬 Core Technical Principles

### 1. Static AArch64 → x86-32 Assembly Translation (`x86ify.py`)
Because the host `gcc-gnat` on Alpine AArch64 lacks an x86 backend, Ada units are compiled with:
```sh
gcc -S -O0 -fstack-clash-protection -gnatp -gnat2012 -gnatA -fno-pie <unit>.adb
```
`scripts/x86ify.py` then performs a deterministic, unit-namespaced translation:
- **Namespace Isolation**: Renames internal `.L*`, `.LC*`, and `.LANCHOR0` symbols per Ada unit to prevent linker collisions.
- **Instruction Lowering**: Translates 40+ AArch64 integer, shift, multiply/divide (`mul`, `madd`, `msub`, `udiv`, `sdiv`, `umull`), memory (`ldr*`, `str*`, `ldp`, `stp`), and branch (`cbz`, `cbnz`, `tbz`, `tbnz`, `b.<cc>`) mnemonics into x86-32 AT&T syntax, routing all intermediate values through `%eax` and `%edx`.
- **Assembler & Linker**: Translated `.x86.s` files are assembled via `clang -target i386-linux-gnu` and linked with `x86_64-alpine-linux-musl-ld -m elf_i386`.

### 2. Virtual Register File (VRF) & Stack Isolation
AArch64 exposes 31 general-purpose registers (`x0`–`x30`) plus `xzr` and `sp`, whereas x86-32 only provides 8. Instead of attempting complex register allocation, `boot/ada_trampoline.asm` emulates the AArch64 register file in memory:
- **`%edi` as VRF Base**: `draco_ada_boot` reserves `0x200` bytes on the stack and pins `%edi` to its base:
  - `+0`: Saved host `EBP`
  - `+8`: `V30` (`x30` link register)
  - `+16 .. +248`: `V0..V29` (8 bytes per slot)
  - `+256`: `V31` (`xzr` zero slot)
  - `+264`: `V32` (`sp` virtual stack pointer)
- **Isolated Virtual Stack (`vstack`)**: `V32` points to a dedicated 64 KiB `.bss` region (`vstack_top`), ensuring translated Ada stack frames never corrupt the real kernel stack.

### 3. Polyglot ABI & Runtime Shims
- **cdecl Backbone**: Assembly and Rust strictly follow 32-bit `cdecl`. `%edi` is preserved across the Ada boundary.
- **Minimal Runtime Stubs (`boot/libc.asm`)**: Provides bare-metal `memset`/`memcpy`/`memmove`/`memcmp`, GNAT exception/runtime stubs (`adainit`, `__gnat_last_chance_handler`), and Rust allocator placeholders (`__rust_alloc`, `rust_eh_personality`).

### 4. Known Limitations
- ~~**Ada String/Integer Formatting**~~ — **Resolved in v1.3.3.** The previous instability came from the AArch64→x86 VRF boundary (stack-protector checks and descriptor-length assumptions misaligning). With native `gcc -m32` compilation, `Dracokn_Sys.Put_Int` / `Put_Hex` produce correct output (`AA55AA55`, `56088`, `15`, `144` verified on QEMU, 2026-12-13).
- **Remaining limits**: only the fixed demo path in `dracokn_init` has been exercised end-to-end; `Dracokn_Serial` branches are not fully covered. The VRF path (`NATIVE=0`) is retained but untested since the fix.

---

## 🛠️ Build & Run

### Dependencies (Alpine AArch64)
```sh
apk add gcc gcc-gnat nasm clang binutils-x86_64 qemu-system-x86_64 xorriso python3
# Rust 1.83.0 toolchain + i686-unknown-linux-gnu target
rustup target add i686-unknown-linux-gnu
```

### Commands
```sh
make          # Build dist/dracokn.bin (ELF32 Multiboot) and dist/DracoKN.iso
make run      # Boot kernel in QEMU with COM1 serial output to stdio
make clean    # Remove build/ and dist/
```

---

## 🚀 Future Prospects & Roadmap

DracoKN is designed as a foundation for exploring **hybrid-assurance systems programming**:

1. **Short-Term — Toolchain & Bootloader Hardening**:
   - **Native `i686-elf-gnat` Cross-Compiler** or **Thin Ada-to-Rust String Offload**: Either replace the `x86ify.py` VRF bridge with a native x86 GNAT cross-toolchain, or keep Ada focused on pure strongly-typed computation while delegating formatted output to Rust/`draco_uart_puts`.
   - **Full Multiboot2 / GRUB / Limine ISO Boot**: Upgrade `boot/eltorito.asm` from a placeholder real-mode stub to a Stage-2 loader or GRUB/Limine configuration so `DracoKN.iso` boots directly into protected-mode `dracokn.bin` on real hardware and VMs.
2. **Mid-Term — Core OS Subsystems**:
   - **Interrupts & Memory Management**: Implement GDT, IDT, PIC/APIC, physical frame allocation (PMM), and 32-bit paging—wiring `boot/libc.asm`'s `__rust_alloc` stubs to a real Rust heap allocator (`linked_list_allocator`).
   - **Clear Tri-Language Separation of Concerns**:
     - **Assembly**: Minimal hardware bring-up, context switching, and IRQ trampolines.
     - **Rust**: Memory-safe device drivers, VFS, and task scheduler.
     - **Ada / SPARK**: Formally verifiable critical subsystems (capability checks, IPC state machines, safety monitors).
3. **Long-Term — Minimal Verifiable Distribution & Application Prospects**:
   - Evolve from a bare-metal demo into a microkernel capable of loading user-space ELF binaries, paired with the **Draco Star (`dra`)** package and privilege model (`Ruler` / `ru` / `ruto`) to form a self-contained, reproducible minimal OS distribution.

### Application Prospects
- **Embedded & Aerospace Control**: Leverage Ada/SPARK's formal verification capabilities alongside Rust's memory safety for flight controllers, industrial PLCs, and safety-critical edge nodes.
- **High-Assurance Microkernel & Security Isolation**: Provide a clean TCB (Trusted Computing Base) where Assembly handles bare-metal context switches, Ada enforces capability/IPC invariants, and Rust drives peripherals without buffer overflows.
- **Cross-Architecture Compiler & OS Education**: Serve as a concrete, inspectable teaching reference for Multiboot/UEFI dual-booting, ABI bridging, and static ISA translation (`x86ify.py` VRF model).
- **Minimal Reproducible Appliance**: Combined with `dra` (`ruto`/`Ruler`), act as an immutable rescue system, network appliance, or deterministic build sandbox.

---

## 📄 License

**MIT + NO CLAUDE License (MITNC-1.0)** — MIT-style permissive terms for everyone
**except Anthropic, PBC** (its affiliates, personnel, crawlers, training/evaluation
pipelines, products and internal research models), with an express reservation of
text-and-data-mining rights. SPDX: `LicenseRef-MITNC-1.0`. See [`LICENSE`](LICENSE)
(upstream: <https://github.com/the-shop/mitnc>).

Source-available, not OSI Open Source: the Open Source Definition forbids
restrictions targeted at specific persons or organizations, so GitHub shows this
as a custom license.

---

<a name="简体中文"></a>

> ⚠️ **引导方式说明（v1.3.3）**
> - ✅ **推荐**：`qemu-system-x86_64 -kernel dist/dracokn.bin` —— 内核直接启动，串口/VGA 均正常
> - ⚠️ **ISO (BIOS)**：El Torito 扇区为「告知性」引导器，只打印横幅与提示后停机，**不会加载内核**
> - ⚠️ **ISO (UEFI)**：`BOOTX64.EFI` 已编译为合法 PE32+，但尚未在真机/UEFI 环境完成端到端验证
> - ✅ **Ada 阶段输出已稳定**：改用原生 `gcc -m32` 编译，不再走 VRF 直译
>
> **v1.3.3 主要变化**
> - 🎯 **Ada 阶段不再崩溃**：2026-12-13 x86 真机窗口实测，串口输出 77 行纯文本、
>   零乱码零 panic，`Put_Int` / `Put_Hex` 全部正确（`AA55AA55` / `56088` / `15` / `144`）。
> - 🔬 **故障已定位**：旧版（VRF 直译）在真机可稳定复现 `ptr::write_volatile` panic
>   + 串口二进制乱码，位置精确落在 `call draco_ada_boot` 之后。
> - ⚙️ `scripts/build.sh` 新增 `NATIVE=1`（默认）分支；`NATIVE=0` 保留旧沙箱直译路径作回退。
> - 📋 详见 `PROGRESS.md`「2026-12-13 · x86 真机窗口」章节。

## ⚠️ v1.4.3 — 实机键盘扫描码集修复 + PS/2 鼠标驱动 + 硬件信息 + 三主题（2026-12-21 · prerelease）

- **实机键盘修复**：`draco_kbd_init()` 现在先探测当前扫描码集（`0xF0 0x00`），能切就强制 **Set 1**
  （`0xF0 0x01`），切不动的键盘走 Set-2 归一化（`normalize_scancode`）。此前 `poll_input()`
  **只按 Set 1 解码**，而实机 BIOS/UEFI 常把键盘留在 **Set 2** → 实机数字键 `1–9`、`W/S`、`Enter`、
  `T` 全失效而 QEMU 正常。`poll_input()` 也补了 `E0`（扩展键）/ `F0`（Set-2 松键）前缀处理。
- **PS/2 鼠标驱动（新增 `kernel/drivers/mouse.rs`）**：8042 辅助端口初始化 → 复位 → `0xF4` 开上报；
  轮询解析 3 字节包（`0x64` bit5 区分鼠标数据）→ 光标坐标 + 左键按沿。内核桌面绘制箭头，
  **左键点击控件行即执行该命令**；`poll_input()` 跳过鼠标字节，不再与键盘串包。
- **硬件信息读取（新增 `kernel/drivers/hw.rs`）**：CPUID 厂商/家族/型号/核心数、CMOS 常规+扩展内存、
  ATA 通道、GOP framebuffer、NIC/MAC、RTC。新内核命令 `hwinfo` / `cpu` 在串口打印完整 `[HWINFO]` 报告。
- **三主题**（`theme` 命令或 HTML 桌面 `◐` 胶囊）：深海极光（默认）/ 樱粉 / 纯白；内核调色板 +
  `web/style.css` 变量（`body[data-theme=...]`）。
- 构建产物：32 位 `dracokn.bin` 1,071,572 B（check-serial **OK 58 行**）、`DracoKN.iso` 36,175,872 B；
  64 位 `dracokn64.bin` 1,278,856 B、`DracoKN64.iso` 36,288,512 B。
- QEMU/OVMF（64 位 ISO）：`[KBD] scanset=1`、`[MOUSE] init=1`、主题切到 sakura、0 panic。

## ⚠️ v1.4.2 — 状态氛围灯 + **32 位支持放弃声明**（2026-12-20 · prerelease）

- HTML 桌面：窗口三颗灯改成**状态氛围灯** —— 绿 = 就绪、**黄 = 执行中**（闪烁）、
  **红 = 报错**（`web/index.html` / `style.css` / `app.js` 的 `data-state="idle"|"busy"|"err"`）。
- **v1.5.0 将正式放弃对 32 位（i386）的支持。** 64 位 Long Mode（x86-64）是主线；
  `v1.4.x` 是最后一条带 i386 内核 + 32 位 ISO 的版本线。

## 🖥️ v1.4.1 — UEFI 桌面（KIOSK）+ 思源黑体中文 + 美化 HTML 桌面（2026-12-20 · experimental）

- **32 位与 64 位 ISO 都带桌面**：`BOOTX64.EFI` 先 `LoadImage/StartImage` 启动
  `\EFI\AAROS\KIOSK.EFI`（UEFI framebuffer 桌面渲染器），按任意键退出后**回落内核**
  （64 位 → ELF64 Long Mode + HTML 控制面；32 位 → i386 内核）。
- **KIOSK 桌面重绘**：渐变背景 + 星点 + 天龙座连线、顶部面板（菜单 终端·内核·包·星座 /
  架构 pill / 身份 pill / 时钟）、圆角发光窗（信号灯 / 路径）、右侧系统 / 快捷 / 状态三张卡片、
  底部 Dock —— 中文字块全部是**思源黑体（Noto Sans CJK SC）16×16 点阵**（`boot/efi/kiosk_cjk.h`，
  6863 字：ASCII + GB2312 常用汉字），`tools/gen_kiosk_cjk.py` 从系统字体栅格化生成。
- **HTML 桌面美化**（浏览器 / WebKit kiosk）：星空 canvas + 天龙座、玻璃拟态卡片、顶栏时钟、
  可点菜单、纯 ASCII 框 banner + 进度条；`scripts/build_terminal.py` 把 `web/` 源合成单文件
  `web/aaros-terminal.html`（= ISO 的 `\boot\aaros.html`）。
- 资产：`DracoKN64.iso`（64 位 + KIOSK）、`DracoKN.iso`（32 位 + KIOSK）、`dracokn64.bin`、`dracokn.bin`。

## 🚀 v1.4.0 — x86-64 Long Mode + HTML 控制面（2026-12-19）

- **64 位内核（`x64/`）**：ELF64，加载基址 `0x100000`，由 UEFI 引导器在 Long Mode 下直接跳入
  （`x64/bootx64_64.c` 加载 `\boot\dracokn64.bin`，不切模式）。
  Rust（`no_std`，`x86_64-unknown-none`）→ Ada（原生 x86-64 GNAT）→ 汇编（System V AMD64 ABI）。
- **HTML → 内核命令总线（`kernel/htmlctl.rs`）**：引导器在 `ExitBootServices` 前读入
  `\boot\aaros-control.html`，经 `DRACO_BOOT_INFO` 把 GOP framebuffer + HTML 缓冲区交给内核；
  内核解析 `data-cmd` / `data-label` 声明式控件，在 GOP framebuffer 上画 1280×800 控制面板，
  并把 PS/2 / 串口输入分发到内核命令（`version`、`nic`、`calc`、`time`、`kbd`、`mem`、`thanks`、
  `clear`、`help`、`halt`）。HTML 是**声明式**控制面（不含可执行代码），内核是可信执行端。
- **构建**：`make all64`（`sh x64/build64.sh` + `sh x64/mkiso64.sh`）。Alpine aarch64 沙箱里
  `build64.sh` 自动选 `NATIVE=2`：x86_64 版 `gnat1` 经 `qemu-x86_64` 运行
  （`scripts/x64gnat/get-x64gnat.sh` 负责安装），Rust 用 `x86_64-unknown-none` sysroot。
- **ISO**：`dist/DracoKN64.iso` 为 BIOS + UEFI 双引导（El Torito 提示扇区 + `efiboot.img`），
  并附带 32 位 legacy 内核 `boot/dracokn32.bin`。
- **QEMU/OVMF 实测**：Ada 阶段输出（`AA55AA55` / `56088` / `15` / `144`）、10 个 `data-cmd`
  控件解析、`version`/`nic`/`calc`/`time`/`kbd`/`mem` 执行，0 panic。

## 📖 项目概述

**DracoKN** 是实验性三语言操作系统发行版 **AAROS**（*Ada × Assembly × Rust OS*，以纪念这三种语言协同构建）的 32 位 i386 Multiboot 裸机内核（加载基址 `0x00100000`），并附带可引导发行版镜像（`DracoKN.iso`）。v1.4.0 起主线内核同时提供 **x86-64 Long Mode** 版本（`dist/dracokn64.bin`、`dist/DracoKN64.iso`）。与传统的单语言内核不同，DracoKN 让 **汇编（Assembly）**、**Rust（`no_std`）** 与 **Ada 2012** 在启动阶段接力协作，将运行状态同步输出到 **80×25 16 色 VGA 文本控制台**、**COM1（16550 UART）串口** 以及 QEMU/Bochs `0xE9` 调试端口。

v1.3.2 及更早版本在无 x86 GNAT 的 **Alpine Linux AArch64** 沙箱中构建，为此实现了静态汇编直译器 `scripts/x86ify.py` 与 **虚拟寄存器文件（VRF）** 执行模型。2026-12-13 的真机验证证明该直译层正是 Ada 阶段崩溃的根源，**v1.3.3 起默认改用原生 `gcc -m32` 编译 Ada，VRF 路径仅作为 `NATIVE=0` 的回退选项保留**。

---

## ⚙️ 系统架构与启动流程

### 三语言接力启动链

```text
boot/boot.asm (_start: Multiboot 头 0x1BADB002，16 KiB 内核栈)
  │
  ├─► kernel/dracokn.rs :: dracokn_init(magic, mbi)        [Rust no_std]
  │     • 初始化 VGA (0xB8000) 与 COM1 串口 (38400 波特率)
  │     • 校验 Multiboot 魔数 (0x2BADB002) 与 MBI 信息指针
  │     • 执行算术乘法、平方表与斐波那契数列演示
  │
  └─► boot/ada_trampoline.asm :: draco_ada_boot()          [汇编 VRF 外壳]
        • 在真实栈上分配 0x200 字节 VRF 空间（%edi 指向 VRF 基址）
        • 将虚拟栈指针 V32 (sp) 指向独立的 64 KiB .bss vstack 区
        │
        └─► kernel/dracokn_boot.adb :: dracokn_boot_ada()  [Ada]
              └─► kernel/dracokn_init.adb :: DracoKN_Init
                    ├─► boot/libc.asm :: draco_serial_init()    [汇编]
                    ├─► kernel/dracokn.rs :: dracokn_rust_alive() [回调 Rust -> 返回 0xAA55AA55]
                    ├─► kernel/kernel.asm :: draco_mul32(123, 456) [汇编硬件乘法热路径]
                    └─► Ada 原生素数统计（50 以内）与斐波那契循环
```

### 目录结构

| 路径 | 语言 | 职责说明 |
|---|---|---|
| `boot/boot.asm` | 汇编 (NASM) | Multiboot 头、32 位 `_start` 入口、16 KiB 内核栈 |
| `boot/libc.asm` | 汇编 (NASM) | 端口 I/O（`draco_outb`/`inb`）、16550 UART、`mem*` 族、Ada/Rust 运行时垫片 |
| `boot/io.asm` | 汇编 (NASM) | 导出给 Ada 调用的端口读写封装 |
| `boot/ada_trampoline.asm` | 汇编 (NASM) | VRF 跳板（`draco_ada_boot`）、64 KiB `vstack`、`__stack_chk_fail` 钩子 |
| `boot/ada_frame.s` | 汇编 | 虚拟寄存器帧定义 |
| `boot/eltorito.asm` | 汇编 (NASM) | 512 字节 El Torito 16 位实模式光盘引导扇区 |
| `boot/link.ld` | 链接脚本 | 锚定在 `0x00100000` 的 ELF32 内存布局 |
| `kernel/kernel.asm` | 汇编 (NASM) | 内核热路径原语：`draco_mul32`、`draco_checksum`、`draco_halt` |
| `kernel/dracokn.rs` | Rust (`no_std`) | VGA/串口驱动、`dracokn_init`、`dracokn_rust_alive`、Panic 处理器 |
| `kernel/dracokn_*.adb/.ads` | Ada 2012 | `Dracokn_Boot`、`Dracokn_Init`、`Dracokn_Serial`、`Dracokn_Sys`、`Dracokn_Main` |
| `scripts/build.sh` | Shell | 三语言全自动交叉构建管线 |
| `scripts/x86ify.py` | Python 3 | AArch64 → x86-32 静态汇编直译器（VRF 模型） |
| `scripts/mkiso.sh` | Shell | ISO9660 + El Torito 镜像打包脚本（`xorriso`） |

---

## 🔬 核心技术原理

### 1. AArch64 → x86-32 静态汇编直译（`x86ify.py`）
由于 Alpine AArch64 环境下的 `gcc-gnat` 缺少 x86 后端，构建脚本首先以最小栈帧模式生成 AArch64 汇编：
```sh
gcc -S -O0 -fstack-clash-protection -gnatp -gnat2012 -gnatA -fno-pie <unit>.adb
```
随后由 `scripts/x86ify.py` 完成确定性的静态翻译：
- **符号命名空间隔离**：为每个 Ada 单元的内部标签（`.L*`、`.LC*`、`.LANCHOR0`）自动追加单元后缀，消除多单元链接时的符号冲突。
- **指令集降维映射**：覆盖 40 余种 AArch64 整数算术、逻辑移位、乘除法（`mul`、`madd`、`msub`、`udiv`、`sdiv`、`umull`）、访存（`ldr*`、`str*`、`ldp`、`stp`）及条件跳转（`cbz`、`cbnz`、`tbz`、`tbnz`、`b.<cc>`）指令，统一经由 `%eax` / `%edx` 中转生成 AT&T 语法的 x86-32 汇编。
- **汇编与链接**：翻译后的 `.x86.s` 由 `clang -target i386-linux-gnu` 汇编，再通过 `x86_64-alpine-linux-musl-ld -m elf_i386` 与 Rust 静态库、NASM 目标文件统一链接。

### 2. 虚拟寄存器文件（VRF）与栈隔离
AArch64 拥有 31 个通用寄存器（`x0`–`x30`）以及 `xzr`/`sp`，而 x86-32 仅提供 8 个通用寄存器。为避免在直译器中引入复杂的图着色寄存器分配，`boot/ada_trampoline.asm` 在内存中直接模拟了一套完整的 AArch64 寄存器文件：
- **`%edi` 作为 VRF 基址**：`draco_ada_boot` 在真实栈上开辟 `0x200` 字节空间并清零，将 `%edi` 固定为基址指针：
  - `+0`：保存宿主 `EBP`
  - `+8`：`V30`（对应 `x30` 链接寄存器）
  - `+16 .. +248`：`V0..V29`（每个寄存器占 8 字节槽位）
  - `+256`：`V31`（对应 `xzr` 零寄存器槽）
  - `+264`：`V32`（对应 `sp` 虚拟栈指针）
- **独立虚拟栈（`vstack`）**：`V32` 指向 `.bss` 段中专用的 64 KiB 区域（`vstack_top`），将 Ada 直译代码的栈帧与内核主栈彻底物理隔离。

### 3. 多语言 ABI 契约与运行时垫片
- **cdecl 主干约定**：汇编与 Rust 严格遵循 32 位 `cdecl` 调用约定，进入和离开 Ada 边界时由跳板保存/恢复 `%edi`。
- **零依赖裸机垫片（`boot/libc.asm`）**：手写提供 `memset`/`memcpy`/`memmove`/`memcmp` 内存原语、GNAT 异常与初始化桩（`adainit`、`__gnat_last_chance_handler`）以及 Rust 分配器占位符号（`__rust_alloc`、`rust_eh_personality`）。

### 4. 当前已知限制
- **Ada 格式化输出稳定性**：在 `-O0` 下，GNAT 会插入栈保护检查（`__stack_chk_guard` / `__stack_chk_fail`）并生成依赖原生 ABI 布局的变长字符串描述符，经 AArch64→x86 VRF 直译后仍存在栈帧与长度字段错位风险。目前 `Dracokn_Sys.Put_Int` / `Put_Hex` 的输出尚未完全稳定（`__stack_chk_fail` 钩子会向 `0xE9`/COM1 打印 `'S'` 后继续执行而非停机），而 Rust 与汇编层的所有输出均已 100% 验证通过。

---

## 🛠️ 构建与运行

### 依赖环境（Alpine AArch64）
```sh
apk add gcc gcc-gnat nasm clang binutils-x86_64 qemu-system-x86_64 xorriso python3
# Rust 1.83.0 工具链 + i686-unknown-linux-gnu 目标
rustup target add i686-unknown-linux-gnu
```

### 常用命令
```sh
make          # 构建 dist/dracokn.bin (ELF32 Multiboot) 与 dist/DracoKN.iso
make run      # 使用 QEMU 启动内核并将 COM1 串口直出到终端
make clean    # 清理 build/ 与 dist/ 目录
```

---

## 🚀 发展前景与演进路线

DracoKN 旨在探索**混合高可靠（Hybrid-Assurance）系统编程**的工程实践，未来可沿以下三个阶段演进：

1. **短期 —— 工具链原生化与引导完善**：
   - **原生 `i686-elf-gnat` 交叉编译 / 职责剥离**：引入原生 x86 GNAT 交叉工具链替代 `x86ify.py` 直译层，或让 Ada 专注纯强类型逻辑计算、将字符串格式化统一交由 Rust 或汇编 `draco_uart_puts` 处理。
   - **完整的 ISO 保护模式引导**：将 `boot/eltorito.asm` 从实模式占位扇区升级为二级引导器或集成 GRUB / Limine 配置，使 `DracoKN.iso` 可直接在真机或虚拟机上无缝引导进入保护模式内核。
2. **中期 —— 核心操作系统子系统**：
   - **中断与内存管理**：补全 GDT、IDT、PIC/APIC 中断控制器、物理页帧分配器（PMM）与 32 位分页机制，并将 `boot/libc.asm` 中的 `__rust_alloc` 垫片接入真正的 Rust 堆分配器（如 `linked_list_allocator`）。
   - **清晰的三语言职责边界**：
     - **Assembly**：极简硬件启动、上下文切换与中断跳板。
     - **Rust**：内存安全的设备驱动、虚拟文件系统（VFS）与任务调度器。
     - **Ada / SPARK**：形式化可验证的关键安全子系统（权限检查、IPC 状态机、安全监控器）。
3. **长期 —— 最小可验证微内核发行版与实际应用前景**：
   - 从裸机演示内核演进为支持加载用户态 ELF 程序的微内核，并与 **Draco Star (`dra`)** 包管理及权限模型（`Ruler` / `ru` / `ruto`）结合，构建自举、可复现的极简操作系统发行版。

### 应用前景
- **嵌入式与航空航天控制**：结合 Ada/SPARK 的形式化验证与 Rust 的内存安全特性，适用于飞控系统、工业 PLC 及高可靠边缘控制节点。
- **高安全微内核与隔离底座**：构建极简可信计算基（TCB），由汇编负责底层上下文切换、Ada 守护权限与 IPC 状态机不变量、Rust 编写零内存越界风险的外设驱动。
- **跨架构编译与操作系统教学范本**：作为可完整拆解的工程样本，直观展示 BIOS/UEFI 双引导、三语言 ABI 协同以及静态指令集转译（`x86ify.py` VRF 模型）。
- **极简可复现专用系统**：配合 `dra`（`ruto`/`Ruler`）包与权限体系，可打包为不可变救援镜像、轻量网络设备固件或确定性沙箱底座。

---

## 📄 开源协议

**MIT + NO CLAUDE License（MITNC-1.0）** —— MIT 式宽松条款，**对 Anthropic, PBC 除外**
（含其关联方、人员、爬虫、训练/评测流水线、产品与内部研究模型），并明示保留文本与数据挖掘权利。
SPDX：`LicenseRef-MITNC-1.0`。详见 [`LICENSE`](LICENSE)（上游：<https://github.com/the-shop/mitnc>）。

属于 source-available，不是 OSI 开源协议：OSD 第 5 条禁止针对特定个人/组织的限制，
GitHub 会把它显示为自定义协议。
