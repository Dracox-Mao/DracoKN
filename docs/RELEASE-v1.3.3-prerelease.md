## v1.3.3 · 预发布（2026-12-13 · 沙箱同步版）

> **这是 prerelease**，不是正式版。归属 v1.3 线内的修补版（`.3`），按约定属于「跨线修补 / 收尾」。

### 一句话

**Ada 阶段不再崩。** 内核改由原生 `gcc -m32` 编译 Ada，彻底绕过 `x86ify.py` / VRF 直译层；
本次又在 AArch64 沙箱里把新内核重跑了一遍 —— 77 行串口输出、零乱码、零 panic。

---

### 这个版本修好了什么

| 项 | v1.3.2 及之前 | v1.3.3 |
|---|---|---|
| 进入 Ada 后串口 | ❌ 二进制乱码 | ✅ 纯文本 |
| `ptr::write_volatile` / `read_volatile` panic | ❌ 触发 | ✅ 无 |
| `index out of bounds` | ❌ 触发 | ✅ 无 |
| `Put_Hex` / `Put_Int` | ❌ 乱码 | ✅ `AA55AA55` / `56088` / `15` / `144` 全对 |
| Ada → Rust 回调 | ⚠️ 能到但伴随 panic | ✅ 干净 |

原生版实测串口（77 行）：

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

### 本次相比「x86 窗口交付包」的新增（沙箱侧）

| 文件 | 改动 |
|---|---|
| `kernel/dracokn.rs` | 新增 `static mut THANKS_PRINTED: bool`，`dracokn_thanks()` 只打印一次（此前 Rust 阶段 + Ada 回调各打一遍） |
| `scripts/check-serial.sh` | **新增**：`qemu -kernel` 跑内核 → 去 CR → 与 golden 逐行 diff；出现 panic / 乱码直接 FAIL |
| `tests/golden/serial-native.txt` | **新增**：77 行串口 golden 基准 |
| `logs/` | 新增 x86 窗口全量日志（`qemu-serial-native.log` 77 行、`qemu-baseline-vrf-sandbox.log` 316 行含乱码对照、P1 dash/bash 对照、`build.log`、`env.txt`） |
| `logs/qemu-serial-native-sandbox-20261213.log` | 新增：AArch64 沙箱复跑日志 |
| `docs/README-2026-12-13-window.md` | 窗口交付说明归档 |
| `docs/RELEASE-v1.3.3.md`、`docs/CONCLUSION-20261213-x86-window.md` | 说明与结论归档 |
| `PROGRESS.md` | 新增「2026-12-13 沙箱同步」条目 |
| `.gitattributes` | 镜像/字体等二进制不做文本转换 |

> ⚠️ `kernel/dracokn.rs` 的 `THANKS_PRINTED` 守卫**尚未重新编译进本附件里的 `dracokn.bin`**
> （沙箱没有 i686 GNAT/rustc）。附件二进制是 x86 窗口产物，串口里 `thanks` 仍会出现两次，
> 下一次在 x86 机器上 `sh scripts/build.sh` 即可去掉。

---

### 产物与校验

| 文件 | 大小 | MD5 | SHA256 |
|---|---|---|---|
| `dracokn.bin` | 791,832 B | `9c16af2e0a2b35c0935935aee813993d` | `d1b8993abeb6923556c5784291f7dcb9e389c3dfe18c57f26007abe590579ef5` |
| `DracoKN.iso` | 35,581,952 B | `51b830967621931dea4915c5956800ca` | `646f1922d5788581341d828ce563d759a6a29e95206bbf00e30757e30b1bb072` |
| `dracokn.bin.orig-sandbox-vrf` | 795,296 B | `32e7ebbd06994b059b37ad4267153349` | 对照组（VRF 版） |

- ISO 结构：BIOS El Torito（`/boot/eltorito.img`）+ UEFI（`/boot/efiboot.img`）双引导
- ISO 内 `/boot/dracokn.bin` 与 `dist/dracokn.bin` MD5 一致（已用 xorriso 提取复核）

### 启动

```sh
# 推荐
qemu-system-x86_64 -kernel dracokn.bin -serial stdio

# 或 ISO（UEFI 路径）
qemu-system-x86_64 -cdrom DracoKN.iso -serial stdio
```

| 分支 | 状态 |
|---|---|
| BIOS 光盘 | ✅ 正常打印横幅（告知性引导器，不加载内核） |
| UEFI 光盘 | ⚠️ `BOOTX64.EFI` 为合法 PE32+，**仍未在真实 UEFI 硬件端到端验证** |
| `qemu -kernel` | ✅ 推荐路径，三语言全链路正常 |

---

### 诚实标注

1. 验证环境是 **WSL2 的 Ubuntu 24.04**（x86 窗口）+ **Alpine AArch64 沙箱 QEMU**（本次复跑），
   都不是物理机裸装。
2. 覆盖的是 `dracokn_init` 的固定演示路径，未覆盖 `Dracokn_Serial` 全部分支。
3. **VRF 直译路径退化为「历史对照组」**：`scripts/x86ify.py`（481 行）、`boot/ada_frame.s`、
   `boot/vreg_defs.s` 仍留在仓库里，`NATIVE=0` 可回退；下一版按计划清理。
4. Draco Star 在 dash 下 `pcore` 会中断（`dracostar/lib/common.sh` 用了 `${VAR//a/b}`），
   属已知问题，本次未改。

---

### 下一步（v1.4.0 预热里承诺的两件事）

1. x86 侧重打 `dracokn.bin`（含 thanks 守卫），跑 `sh scripts/check-serial.sh` 确认 golden 一致
2. 清理 VRF 资产（`x86ify.py` / `ada_frame.s` / `vreg_defs.s` / `NATIVE=0` 分支）
3. 64 位 Long Mode 迁移（长期主轴，不在本预发布范围）
