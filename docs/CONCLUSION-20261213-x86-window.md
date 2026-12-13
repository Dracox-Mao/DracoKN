# DracoKN — 2026-12-13 x86 真机窗口 · 结论摘要

## 一句话结论

**Ada 在原生 x86 编译下完全正常。VRF 直译确认是 Ada 阶段崩溃的元凶。**

---

## 证据对照

| 检查点 | 沙箱版（VRF 直译） | 原生 `-m32` |
|---|---|---|
| Rust 阶段（`_start → dracokn_init`） | ✅ 正常 | ✅ 正常 |
| 进入 Ada 后的串口 | ❌ 二进制乱码 | ✅ 纯文本 |
| `ptr::write_volatile` / `read_volatile` panic | ❌ 触发 | ✅ 无 |
| `index out of bounds` | ❌ 触发 | ✅ 无 |
| `__stack_chk_fail`（`'S'`） | ❌ 状态已坏 | ✅ 未触发 |
| `Put_Hex` 输出 | ❌ 乱码 | ✅ `AA55AA55` |
| `Put_Int` 输出 | ❌ 乱码 | ✅ `56088` / `15` / `144` 全对 |
| Ada → Rust 回调 | ⚠️ 能到但伴随 panic | ✅ 干净 |

---

## 关键串口输出（原生版，77 行，零乱码）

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

---

## 对照：沙箱版跑出来的故障（原文摘录）

```
[RUST] control -> Ada (asm trampoline)
…
unsafe precondition(s) violated: ptr::read_volatile requires that the pointer argument is aligned and non-null
unsafe precondition(s) violated: ptr::write_volatile requires that the pointer argument is aligned and non-null
index out of bounds: the len is …
<Rust thanks 横幅之后, 串口持续输出二进制乱码>
[RUST] ~ called from Ada: rust still alive ~
```

故障位置精确落在 `call draco_ada_boot` 之后，Rust 自身代码在此之前完全正常。

---

## 按要求对照 PROGRESS.md 的结论分支

| 结果 | 含义 | 后续 |
|---|---|---|
| **不崩了** ✅ 本次命中 | VRF 确认是元凶 | 删除 `x86ify.py`（481 行）及所有 VRF 代码；记录「VRF 已废弃」 |
| 仍然崩 | 问题在 Ada 源码 | — |
| 编译不过 | GNAT `-m32` 环境有问题 | — |

**本次未执行删除**：理由是删除不可逆，且保留对照组二进制
（`dist/dracokn.bin.orig-sandbox-vrf`）对后续回归更有价值。
删不删由你决定，具体清单见 README 第五节。

---

## P1：真机跑 Draco Star 测试

| 测试 | bash 5.2.21 | dash 0.5.12 | 判断 |
|---|---|---|---|
| `tests/pcore.sh` | **57/57** | 18 项后中断 | 仅解释器差异 |
| `tests/e2e.sh` | **27/27** | 第 1 项失败 | 仅解释器差异 |
| `tests/ptools.sh` | 3 项失败 | 3 项失败 | 已知坏测试 |

根因：`dracostar/lib/common.sh` 用了 `${VAR//a/b}`，dash 不支持。
Alpine 的 BusyBox ash 支持，所以沙箱一直是全绿。
→ **真机上没有新发现的 Draco Star 缺陷**，对应原计划工程债 2.7。

---

## 需要你知道的三个限定

1. **环境是 WSL2 的 Ubuntu 24.04，不是物理机裸装**。CPU 真实、`gcc -m32` 真实，
   但 QEMU 用的是模拟器而非真机硬件。
2. **单次窗口、单次运行**。是强证据，不是统计结论。
3. **覆盖的是 `dracokn_init` 的固定演示路径**，未覆盖 `Dracokn_Serial` 全部分支。

---

## 产物清单

| 文件 | 说明 |
|---|---|
| `dist/dracokn.bin` | **原生 `-m32` 内核**（774 KB，无 VRF），本次新构建 |
| `dist/DracoKN.iso` | 基于新内核的 ISO（34 MB，BIOS + UEFI） |
| `dist/dracokn.bin.orig-sandbox-vrf` | 对照组：沙箱版原样二进制，用于复现故障 |
| `logs/qemu-serial-native.log` | 原生版串口输出（77 行，干净） |
| `logs/qemu-baseline-vrf-sandbox.log` | 沙箱版串口输出（316 行，含乱码） |
| `logs/build.log` | 完整原生构建日志 |
| `logs/env.txt` | 环境版本记录 |
| `logs/p1-*.log` | P1 测试日志（dash / bash 两套） |
