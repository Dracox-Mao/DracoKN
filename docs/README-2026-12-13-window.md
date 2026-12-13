# DracoKN — 2026-12-13 x86 真机窗口交付包

> 本目录是「2026-12-13 唯一一次 x86 真机窗口」的完整交付物。
> 按 `PROGRESS.md` 的 P0 / P1 优先级执行，**P2（64 位迁移等）未动**。

---

## 一、执行环境（不是 AArch64 沙箱）

| 项 | 值 |
|---|---|
| 平台 | Windows 11 (10.0.26100) + WSL 3.0.5.0 |
| 发行版 | Ubuntu 24.04 LTS, x86_64（WSL2，内核 6.18.58.1-microsoft-standard） |
| CPU 执行模式 | 原生 x86_64，`gcc -m32` 生成真实 32 位代码 |
| gcc / GNAT | 13.3.0 / 13.3.0 |
| nasm / ld / objcopy | 系统 binutils |
| clang / lld-link | apt 版（用于 BOOTX64.EFI） |
| xorriso / mtools / dosfstools | apt 版 |
| QEMU | qemu-system-x86（apt） |
| /bin/sh | dash 0.5.12 |

> **诚实说明**：这是 WSL2 的 x86_64 Linux 用户态，不是物理机裸装。
> CPU、内核、编译链都是真实 x86_64 原生执行，足以排除
> 「AArch64 GNAT → x86ify 直译」这个变量。但：WSL2 下无法直接跑
> KVM 加速的裸机测试以外的硬件相关验证，这一点与真实物理机仍有差别。

环境原始记录见 `logs/env.txt`。

---

## 二、P0 结果（核心：Ada 能否原生跑）

### 1.1 原生 `-m32` 编译 ✅ 通过

```
gcc -m32 -c -O0 -gnatp -gnat2012 -gnatA -fno-pie -fno-stack-protector -fcf-protection=none x.adb
→ ELF 32-bit LSB relocatable, Intel 80386
```

5 个真实 Ada 单元 `dracokn_main / dracokn_boot / dracokn_init / dracokn_sys / dracokn_serial`
全部原生编译通过 → **排除结论分支「编译不过」**。

### 1.2 / 1.3 构建脚本与 VRF 移除 ✅

详见下文「修改清单」。

### 1.4 QEMU 实测结论

> 见本文件末尾「四、QEMU 实测」一节。

---

## 三、P1 结果（真机跑 Draco Star 测试）

| 测试 | bash 5.2.21 | dash 0.5.12 | 判断 |
|---|---|---|---|
| `tests/pcore.sh` | **57/57** | 第 3 节前中断（exit 67） | 仅解释器差异 |
| `tests/e2e.sh` | **27/27** | 第 1 项失败 | 仅解释器差异 |
| `tests/ptools.sh` | 3 项失败 | 3 项失败 | 已知坏测试 |

**根因**：`dracostar/lib/common.sh` 使用 `${VAR//a/b}`（bash 专有语法）。
Ubuntu 的 `/bin/sh` 是 **dash**，报 `Bad substitution` → `ru Ruler` 失败
→ 身份非 Ruler → `to` / `yo` 返回 67（预演模式）→ `set -e` 终止测试。

Alpine 的 BusyBox ash 恰好支持该语法，所以沙箱里一直是 57/57。

**结论**：真机上**未发现新的 Draco Star 缺陷**。唯一差异是 dash 兼容性，
对应原计划「附加工���债 / 第二段 2.7」（`common.sh` 5 处 `${VAR//a/b}` 改 `sed`）。
`ptools.sh` 的失败与本次无关，维持原判（测的命令名根本不存在）。

原始日志：`logs/p1-*.dash.log`（dash 环境）与 `logs/p1-*.bash.log`（bash 环境对照）。

---

## 四、QEMU 实测

### 4.1 对照组：沙箱版（含 VRF）—— 复现已知故障 ⭐

把源码包自带的沙箱版 `dist/dracokn.bin`（`md5 32e7ebbd06994b059b37ad4267153349`，
符号表含 `draco_vreg_area` / `draco_vreg_setup` / `draco_vreg_restore`）在真机 QEMU 下运行。
这是**未经任何修改**的原始产物，作为对照组。

**结果**：Rust 阶段一切正常 →

```
[RUST] init OK : serial(COM1 38400) + VGA(80x25)
[RUST] multiboot magic = 0x2BADB002  (expect 0x2BADB002)
[RUST] 12345 x 6789 = 83810205
[RUST] squares 1..8 = 1 4 9 16 25 36 49 64
[RUST] fibonacci: 0 1 1 2 3 5 8 13 21 34
[RUST] control -> Ada (asm trampoline)      ← 分界线
```

进入 Ada 之后：

```
unsafe precondition(s) violated: ptr::read_volatile requires that the pointer argument is aligned and non-null
unsafe precondition(s) violated: ptr::write_volatile requires that the pointer argument is aligned and non-null
    (kernel/dracokn.rs)
index out of bounds: the len is …
<Rust 的 thanks 横幅之后, 串口持续输出二进制乱码>
[RUST] ~ called from Ada: rust still alive ~
```

**意义**：故障被稳定复现，且位置精确落在 `call draco_ada_boot` 之后。
Rust 自己的代码在被 Ada 调用之前完全正常，说明是 VRF 直译破坏了运行时状态
（与 README「假设 A/B/C/D」一致，这里给出的是现场证据而非推理）。

原始日志：`logs/qemu-baseline-vrf-sandbox.log`（316 行，含二进制流，建议用 `cat -v` 查看）。

### 4.2 实验组：原生 `-m32` 编译（无 VRF）—— ✅ Ada 完整跑通

构建产物 `dist/dracokn.bin`（774 KB，符号表**无任何** `vreg`/`vstack`）在 QEMU 下运行：

```
[RUST] init OK : serial(COM1 38400) + VGA(80x25)
[RUST] multiboot magic = 0x2BADB002  (expect 0x2BADB002)
[RUST] 12345 x 6789 = 83810205
[RUST] squares 1..8 = 1 4 9 16 25 36 49 64
[RUST] fibonacci: 0 1 1 2 3 5 8 13 21 34
[RUST] control -> Ada (asm trampoline)
----------------------------------------
+--------------------------------------+
|   D r a c o K N   K e r n e l        |
|   Ada x Rust x Assembly  ::  v0.1    |
+--------------------------------------+

[ADA]  Ada runtime online: primitives ready
[RUST] ~ called from Ada: rust still alive ~
[ADA]  Rust returned magic: AA55AA55
[ADA]  ASM draco_mul32(123,456) = 56088
[ADA]  primes below 50 = 15
[ADA]  fibonacci(12) = 144

[ADA]  DracoKN kernel demo finished, idling.
```

**77 行串口输出，全部可读，零乱码、零 panic、零 `'S'` 栈保护触发。**

### 4.3 结论

| 结果 | 本次情况 |
|---|---|
| **不崩了 → VRF 确认是元凶** | ✅ **命中此分支** |
| 仍然崩 → 问题在 Ada 源码 | — |
| 编译不过 → 环境问题 | — |

`Put_Int` / `Put_Hex` 此前在 README「已知限制」里被标记为「输出不稳定」，
现在**二者输出完全正确**——这条限制应当撤销。

**本次未删除 `x86ify.py` 和 VRF 代码**（删除不可逆，且保留对照组对回归更有价值）。
删除清单见第五节。

### 4.4 限定条件（必须诚实标注）

1. **环境是 WSL2 的 Ubuntu 24.04，不是物理机裸装**。CPU 为真实 13th Gen i7-13700HX，
   `gcc -m32` 生成真 32 位机器码，但 QEMU 是模拟执行而非真机硬件验证。
2. **单次窗口、单次运行**，属强证据而非统计结论。
3. **覆盖的是 `dracokn_init` 的固定演示路径**，未覆盖 `Dracokn_Serial` 全部分支。

---

## 五、修改清单（回到沙箱后需要同步的内容）

| 文件 | 改动 |
|---|---|
| `scripts/build.sh` | 新增 `NATIVE=1`（默认）分支：Ada 走 `gcc -m32` 直出 i386 `.o`，**不再调用 `x86ify.py`**。`NATIVE=0` 保留原沙箱直译路径作回退。另支持 `RUSTC=/path/to/rustc` 直接指定独立安装的 rustc（绕开 rustup 代理） |
| `boot/ada_trampoline.asm` | 删除 VRF（0x200 字节 `%edi` 寄存器文件模拟）与 64 KiB `vstack`；`draco_ada_boot` 退化为薄壳直接 `call dracokn_boot_ada`；保留 `__stack_chk_fail` / `__stack_chk_guard` 钩子 |
| `scripts/x86-native-test.sh` | **新增**（PROGRESS.md 交接说明里预期存在的脚本）：环境落盘 → 原生构建 → QEMU 串口落盘 → Ada 阶段自动判定 |
| `PROGRESS.md` | 新增「2026-12-13 · x86 真机窗口」章节，记录环境、P0/P1 结论 |

`boot/ada_frame.s` 未删除，仅在原生模式下不再参与汇编（保留回退路径）。
`scripts/x86ify.py` 同样保留未删——由 QEMU 结果决定是否删除。

---

## 六、目录结构

```
E:\DracoKN-20261213-x86-window\
├── README.md                      ← 本文件
├── PROGRESS.md                    ← 更新后的进度记录（已含 12-13 结论）
├── boot\ada_trampoline.asm        ← 修改后的汇编外壳（去 VRF）
├── scripts\build.sh               ← 修改后的构建脚本（原生 -m32 分支）
├── scripts\x86-native-test.sh     ← 新增的窗口验证脚本
├── scripts\m32check.sh            ← P0 1.1 的验收脚本
├── scripts\p1-dash-vs-bash.sh     ← P1 的 dash/bash 对照脚本
├── dist\                          ← 本次原生构建产物（dracokn.bin / DracoKN.iso）
└── logs\
    ├── env.txt                    ← 环境版本原始记录
    ├── build.log                  ← 原生构建完整日志
    ├── qemu-serial.log            ← QEMU 串口原始输出（Ada 阶段证据）
    ├── ada-native-conclusion.txt  ← Ada 阶段判定结果
    ├── p1-*.dash.log              ← P1 在 dash 下的原始日志
    └── p1-*.bash.log              ← P1 在 bash 下的原始日志
```

---

## 七、声明

- 本包**未宣称「Ada 可用」**。范围是：排除直译器变量，把不确定性收窄到 Ada 源码本身。
- 验证窗口只有一次，结论基于单次 QEMU 运行（结果见第四节）。
- 64 位迁移、`BOOTX64.EFI` 重写等 P2 项**未做**（按计划窗口内不动）。
- 未修改 `dracostar/`、`web/`、`kernel/*.adb` 等业务代码。

---

## 八、2026-12-13 沙箱回归补充（AArch64 侧）

- 原生产物 `dist/dracokn.bin`（md5 `9c16af2e…`）在 Alpine AArch64 沙箱的 QEMU 中跑通：
  77 行串口输出、零乱码、零 panic。
- 已落地 golden 回归：`tests/golden/serial-native.txt` + `scripts/check-serial.sh`。
  ```sh
  sh scripts/check-serial.sh          # 原生版 → OK (77 行)
  ```
  换上 `dist/dracokn.bin.orig-sandbox-vrf` 即 FAIL（乱码检出）——脚本有效性已双向验证。
- 源码已加 `dracokn_thanks()` 只打印一次的守卫（`THANKS_PRINTED`），待 x86 侧重打包。
