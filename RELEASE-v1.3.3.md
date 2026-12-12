# AAROS v1.3.3 — Ada 阶段修复：原生 i386 编译

> 类型：修补版（v1.3 线内，按「`.2`、`.3`… 修补/跨线」约定）
> 基于：v1.3.2

## 一句话

**Ada 阶段不再崩溃。** 改用原生 `gcc -m32` 编译 Ada，彻底绕过 `x86ify.py` / VRF 直译层。

---

## 这个版本解决了什么

v1.3.2 及之前，内核进入 Ada 阶段后会：

- 串口持续输出**二进制乱码**
- 触发 `unsafe precondition(s) violated: ptr::write_volatile / read_volatile`
- 触发 `index out of bounds`

v1.3.3 在真实的 x86 环境下实测，上述症状**全部消失**：

```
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

77 行串口输出，零乱码，零 panic。`Put_Int` / `Put_Hex` 输出**全部正确**
（此前 README 里「Ada 格式化输出不稳定」这条已知限制**已撤销**）。

---

## 怎么定位到的

| 步骤 | 结果 |
|---|---|
| 用原生 `gcc -m32` 编译 5 个 Ada 单元 | 全部产出合法的 i386 目标文件 |
| 移除 VRF 寄存器模拟与 64 KiB `vstack` | 链接通过，符号表无 `vreg`/`vstack` |
| 对照组：旧版（VRF 直译）在 QEMU 跑 | **稳定复现**故障，位置精确落在 `call draco_ada_boot` 之后 |
| 实验组：原生版在 QEMU 跑 | **完整跑通**，零乱码 |

旧版出问题时，Rust 自己的代码在被 Ada 调用之前完全正常 —— 这说明被破坏的是
运行时状态，而不是 Ada 源码本身的逻辑错误。

---

## 变更清单

| 文件 | 变更 |
|---|---|
| `scripts/build.sh` | 新增 `NATIVE=1`（默认）分支：Ada 走 `gcc -m32` 直出 i386 `.o`，不再调用 `x86ify.py`。`NATIVE=0` 保留旧沙箱直译路径作回退。支持 `RUSTC=/path/to/rustc` |
| `boot/ada_trampoline.asm` | 删除 VRF（0x200 字节寄存器文件模拟）与 64 KiB `vstack`；`draco_ada_boot` 退化为薄壳；保留 `__stack_chk_fail` 钩子 |
| `scripts/x86-native-test.sh` | 新增：环境记录 → 原生构建 → QEMU 串口落盘 → Ada 阶段自动判定 |
| `README.md` | 中英文更新为 v1.3.3；已知限制中 Put_Int/Put_Hex 一条标记为 Resolved |
| `PROGRESS.md` | 新增「2026-12-13 · x86 真机窗口」章节（环境、对照组、结论、限定条件） |

**未改**：`dracostar/`、`web/`、`kernel/*.adb/.ads`、`kernel/dracokn.rs` 等业务代码。

---

## 产物与校验

| 文件 | 大小 | SHA256 |
|---|---|---|
| `dracokn.bin` | 791,832 B | `d1b8993abeb6923556c5784291f7dcb9e389c3dfe18c57f26007abe590579ef5` |
| `DracoKN.iso` | 35,581,952 B | `ac8e40fc5e35ccc609bbf82780aa096c5124ef61bdb8b93dd8e33df4172d4c27` |

ISO 结构：BIOS El Torito（`/boot/eltorito.img`）+ UEFI（`/boot/efiboot.img`）双引导。
ISO 内 `/boot/dracokn.bin` 与 `dist/dracokn.bin` MD5 一致（`9c16af2e0a2b35c0935935aee813993d`）。

---

## 启动方式

```sh
# 推荐：QEMU 直接加载内核
qemu-system-x86_64 -kernel dracokn.bin -serial stdio

# 或从 ISO 启动（UEFI 路径）
qemu-system-x86_64 -cdrom DracoKN.iso -serial stdio
```

| 分支 | 状态 |
|---|---|
| BIOS 光盘 | ✅ 正常打印横幅（告知性引导器，不加载内核） |
| UEFI 光盘 | ⚠️ 已编译为合法 PE32+，尚未在真机 UEFI 硬件完成端到端验证 |
| `qemu -kernel` | ✅ 推荐路径，三语言全链路正常 |

---

## 已知限制与诚实标注

1. **验证环境是 WSL2 的 Ubuntu 24.04，不是物理机裸装**。CPU 真实（Intel i7-13700HX），
   `gcc -m32` 生成真 32 位机器码，但 QEMU 是模拟执行。
2. **单次窗口、单次运行**。这是「VRF 是元凶」的强证据，不是统计结论。
3. **覆盖的是 `dracokn_init` 的固定演示路径**，未覆盖 `Dracokn_Serial` 全部分支。
4. **VRF 代码未删除**，仅改为默认不走。`x86ify.py`、`boot/ada_frame.s`、
   `NATIVE=0` 分支均保留，便于回归对比与必要时回退。
5. **Draco Star 在 dash 下有兼容问题**（`common.sh` 使用 bash 专有语法），
   属既有工程债，v1.3.3 未修。

---

## 下一步

- 确认不再需要沙箱直译路径后，删除 `scripts/x86ify.py`、`boot/ada_frame.s` 和 `NATIVE=0` 分支
- 把原生 `-m32` 构建接入 CI（Ubuntu 24.04 runner 即可，无需 AArch64 沙箱）
- 把本版串口输出存为 golden file，作为回归基准
- 继续 v1.4.0 的 64 位 Long Mode 迁移（不在 v1.3.3 范围）
