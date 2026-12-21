# DracoKN & AAROS 开发进展记录

> 本文件由 `dracokn-dev` skill 维护，供跨模型交接时快速同步最新状态。
> **约定：所有与 DracoKN / AAROS 相关的内容一律写入本文件，不写入日记忆。**

---

## 2026-12-21 · 协议变更：MIT → MITNC-1.0（MIT + NO CLAUDE License）

- 主人要求把 DracoKN/AAROS 的开源协议改成 MITNC（反抗 Anthropic）。
- 采用上游正式文本 <https://github.com/the-shop/mitnc> 的 **MITNC-1.0**
  （MIT + NO CLAUDE License，SPDX `LicenseRef-MITNC-1.0`），版权行 `Copyright (c) 2026 Dracox-Mao`；
  保留原 LICENSE 末尾的第三方字体声明（Ubuntu Font Licence 1.0 / SIL OFL 1.1）。
- 影响文件：`LICENSE`、`README.md`（中英 License 段）、`CONTRIBUTING.md`、
  `kernel/dracokn.rs`（thanks 输出行 `[LICENSE] DracoKN / AAROS : MITNC-1.0 (MIT + NO CLAUDE)`）、
  `tests/golden/serial-native.txt`、`web/app.js` / `web/aaros-dillo.html` / `web/aaros-terminal.html`、
  `DracoKN-HTML控制内核-测试日志.txt`。
- 重编：32 位 `dracokn.bin` 1,071,604 B / `DracoKN.iso` 36,179,968 B；64 位 `dracokn64.bin` 1,278,888 B /
  `DracoKN64.iso` 36,288,512 B。`check-serial.sh` **OK 58 行**（golden 同步更新）。
- QEMU/OVMF 64 位：`[LICENSE] DracoKN / AAROS : MITNC-1.0 (MIT + NO CLAUDE)`、`[KBD] scanset=1`、`[MOUSE] init=1`。
- GitHub 把 LICENSE 显示为 Other / NOASSERTION（OSD §5 禁止针对特定组织的限制 → source-available，非 OSI）。
- 「MITNC」不是标准 SPDX，正式字段用 `LicenseRef-MITNC-1.0`（本仓库无 package.json/Cargo.toml，无元数据需改）。

## 2026-12-21 · v1.4.3 — 实机键盘扫描码集修复 + PS/2 鼠标驱动 + 硬件信息 + 三主题 ✅

### 输入
- 上传 `shared-832b3c7c.gz`（`dracokn-v143-pkg/`）：`kernel/drivers/{kbd.rs,mouse.rs,hw.rs,mod.rs}`、
  `kernel/htmlctl.rs`、`web/{index.html,style.css,app.js,aaros-terminal.html}`、`build/librust.a`、
  `README.md`（包内说明）。
- 之前一版上传 `shared-0950b819.gz` 与 v1.4.2 的 web 完全相同（无新改动），已忽略。

### 改了什么
- **kbd.rs**：`draco_kbd_init()` 探测扫描码集(`0xF0 0x00`) → 强制 Set 1(`0xF0 0x01`)；切不动则
  `SCANSET=2` 走 `normalize_scancode()`（Set2→Set1：数字 1..9、T、Enter、E0 方向键）。
  新增导出 `draco_kbd_scanset()` / `normalize_scancode()`。
- **mouse.rs（新）**：8042 辅助端口初始化（`0xA8` 使能 → `0xFF` 复位 → `0xF4` 开上报）；轮询 3 字节包
  （flags/dx/dy，X/Y 溢出丢弃）；导出 `draco_mouse_init/poll/x/y/click/set_pos/ready`。
- **hw.rs（新）**：CPUID（vendor/family/model/stepping/logical cpus）、CMOS 常规+扩展内存、
  ATA 通道存活、GOP framebuffer（由 htmlctl 传入）、NIC/MAC、RTC。
  ⚠️ 修了 `cpuid()` 的 inline asm：x86-64 下 LLVM 保留 rbx、`out("ebx")` 编译报错
  → 改为 `push/pop rbx` + `mov {b:e}, ebx`（`#[cfg(target_arch="x86_64")]` / `x86` 两分支）。
- **htmlctl.rs**：
  - `poll_input()` 支持 E0 / F0 前缀；按 `draco_kbd_scanset()` 选解码；**新增 `0x64 bit5` 判断——
    鼠标数据直接 return None**，避免鼠标包被当扫描码（原实现两处都读 `0x64 & 1` 会串包）。
  - 新命令 `cpu` / `cpuid` / `hwinfo` → `hwinfo_report()` 串口打印 `[HWINFO]`；`theme` → 三主题循环。
  - 调色板 `Palette`（P_OCEAN / P_SAKURA / P_WHITE）+ `THEME` 状态；主循环 `b't'` 切主题。
  - 鼠标接入：`draco_mouse_poll()` 变化即重绘、`draco_mouse_click()` 命中控件行即 `run_cmd`（`mouse_hit()`）。
  - 主循环 `t` 分支 + `SELECTED` 高亮重绘。
- **web/**：三主题（`body[data-theme="sakura"|"white"]` 变量表）、`◐` 主题胶囊 `pill-theme`、
  `theme [ocean|sakura|white]` 命令、`hwinfo` 命令（前端枚举展示）。
  `scripts/build_terminal.py` 重新合成 → `web/aaros-terminal.html` 347,506 B（与包内一致，可复现）。
- `README.md`：中/英各加 v1.4.3 段；`PROGRESS.md`：本条目。

### 构建（沙箱 NATIVE=2，Alpine aarch64）
- 32 位：`NATIVE=2 sh scripts/build.sh` → `dist/dracokn.bin` 1,071,572 B（含 `draco_mouse_*` / `hw` 符号），
  `dist/DracoKN.iso` 36,175,872 B
  - ⚠️ 32 位构建需把 `build/librust.a`（包内自带的 32 位静态库）放回 `build/librust.a` 才链接得到新符号；
    脚本第 2 步会**重新编译 Rust**（aarch64 rustc 的 i686 目标），实测也能编过并产出新符号。
- 64 位：`NATIVE=2 sh x64/build64.sh` → `dist/dracokn64.bin` 1,278,856 B；
  `sh x64/mkiso64.sh` → `dist/DracoKN64.iso` 36,288,512 B（ESP 含新 BOOTX64.EFI + dracokn64.bin + aaros-control.html）。
- 串口 golden：`sh scripts/check-serial.sh tests/golden/serial-native.txt` → **OK 58 行**
  （dracokn.bin md5 `ef4f5400…`）。
- QEMU/OVMF（`edk2-x86_64-code.fd` + 4MB varstore，`-machine q35 -m 256 -cdrom DracoKN64.iso`）：
  `[KBD] scanset=1` / `[MOUSE] init=1` / `parsed 10 data-cmd controls` / 串口注入 `t` → `[THEME] switch to sakura`；
  注入数字键 → 对应命令执行（`9`→clear / `3`→nic / `6`→mem 等）；0 panic。
  ⚠️ 坑：沙箱里 `-bios /tmp/ovmf.fd` 报 "could not load PC BIOS"（该文件是旧 dump），
  改用 `-drive if=pflash,format=raw,readonly=on,file=/usr/share/qemu/edk2-x86_64-code.fd` + 4MB 零填 varstore 才行。
- ⚠️ 32 位 ISO 在 OVMF 下停在 KIOSK 画面（`while(1) pause`，设计如此，不回落内核），
  所以 32 位的内核验证走 `check-serial.sh`（-kernel 方式）+ 符号检查。

### 遗留 / 下一步
- 32 位 ISO 的 KIOSK 仍是 1.4.1 的 32 位 UI（未做三主题/鼠标的 32 位 KIOSK 适配，1.5.0 起弃 32 位）。
- 实机键盘 Set2 路径只在 QEMU（Set1 默认）验证过 scanset=1；Set2 归一化靠代码审查 + `normalize_scancode` 单测人工对照。
- 1.5.0 路线图（原生文件管理 / 本机 GUI 安装 / USB / OpenClaw / llama.cpp）未动。

---

## 2026-12-20 (深夜·2) · v1.4.2 — 信号灯改「状态氛围灯」+ 1.5.0 正式放弃 32 位支持声明

### 输入/改动

- 上传 `shared-7b4c0311.gz`（`dracokn-ambient-changed-src`：`web/index.html` / `style.css` / `app.js`）
  = HTML 桌面美化后的**状态氛围灯**：
  - `.lights` 加 `id="lights" data-state="idle"`；三颗灯默认暗（`#2a3742` 半透明）
  - 状态色：`idle` = 绿 `.l3`；`busy` = 黄 `.l2`（闪烁 `led-blink`）；`err` = 红 `.l1`
  - `app.js`：`setLights()`；`submit()` 里执行命令 → `busy` → 等 320ms（保证黄灯可见）→
    按退出码 `r !== 0 ? "err" : "idle"`
- 重新 `python3 scripts/build_terminal.py` → `web/aaros-terminal.html`（341011 B）
- 32 位内核重建（NATIVE=2）→ 1,059,600 B（注意：`htmlctl_font.rs` 也被 32 位 kernel mod 进去，
  内核从 827,696 → 1,059,600 B、ISO 35,915,776 → 36,153,344 B；32 位用不到，**1.5.0 弃 32 位**）
- 32 位 golden `check-serial.sh`：**OK 58 行**；`dracokn.bin` md5 `ce990612…`
- 64 位 ISO 不受影响（无 aaros.html，走内核内桌面）：36,020,224 B；`dracokn64.bin` 1,255,344 B

### 版本号 / 声明

- **主人在 v1.4.2 release notes 里定调：v1.5.0 将正式放弃对 32 位（i386）的支持。**
- v1.4.2 = prerelease（修补版，`.2` = 修补/过渡）

---

## 2026-12-20 (深夜) · 方案 A — 把 KIOSK 桌面搬进内核 (`htmlctl.rs`)，64 位 ISO 去掉 KIOSK.EFI ✅

> 动机：KIOSK.EFI 画得好看但**执行不了命令**，`htmlctl.rs` 能执行命令但画得简陋。
> 把 KIOSK 的视觉（思源黑体 16px CJK + 8px ASCII、渐变/星点/天龙座、面板/圆角窗/卡片/Dock）
> 移植进内核，**删掉 KIOSK.EFI 这一层** —— 内核自绘桌面 + 真实命令执行。

### 改动

| 文件 | 内容 |
|---|---|
| `tools/kiosk_cjk_to_rs.py` | **新增**：把 `boot/efi/kiosk_cjk.h`（C 字模表）转成 `kernel/htmlctl_font.rs` |
| `kernel/htmlctl_font.rs` | **新增（自动生成，864 KB）**：`CJK_CP[6768]` / `CJK_BIT[6768][16] (u16)` / `ASCII_BIT[95][16] (u8)` / `cjk_lookup()` |
| `kernel/htmlctl.rs` | **重写渲染**：删 `FONT8`/`put_ascii`；`draw_text` 走 UTF-8 解码 → ASCII 8x16 / CJK 16x16；新增 `vgrad/round_rect/round_frame/glow_rect/dot/draw_stars/draw_draco/card/rtc_hhmm/text_w`；`draw_panel` 改为 **KIOSK 同款桌面**（顶栏：时钟走 CMOS RTC；窗口：10 个 HTML `data-cmd` 控件列表带选中高亮 + label + cmd 尾注；右侧 系统/快捷/状态 三卡片；底部 Dock + 状态栏显示最近 `RESULT`） |
| `kernel/htmlctl.rs` `fill_rect` | **性能优化**：裁剪一次 + word 算一次 + 逐行写（draw_panel 从 >30s 降到 <14s） |
| `x64/bootx64_64.c` | 删 `try_launch_kiosk()` 及调用（不再 LoadImage KIOSK） |
| `x64/mkiso64.sh` | 不再编译/打 KIOSK.EFI，不再放 `boot/aaros.html`；ESP 只有 BOOTX64.EFI + dracokn64.bin + aaros-control.html |

### 验证（QEMU/OVMF 1280×800）

- 启动 → 内核 `htmlctl_main` → 桌面完整渲染（14s 内）：顶栏时钟 `09:21`、窗口标题 `draco-star — user@AAROS: /`、
  10 控件列表（第 1 条是 HTML 的 `data-cmd="..."` 占位）、右栏三卡片、Dock、底部 `READY: select a control...`
- 串口注入 `3` → `[HTMLCTL] exec: [nic]` → `NIC vendor=0x8086 device=0x100E / MAC 52:54:00:12:34:56`
  → 屏幕高亮行移到第 3 条、状态栏显示 `NIC: e1000 found, MAC read OK`，**0 panic**
- `dist/dracokn64.bin` 1,254,880 B（含 864 KB 字库）；`dist/DracoKN64.iso` 36,020,224 B
- ESP 内容：`BOOTX64.EFI` / `dracokn64.bin` / `aaros-control.html`（无 KIOSK.EFI）

### 注意

- 已知：第 1 个控件显示 `....` — 因为 `web/aaros-control.html` 里第一条 `data-cmd="..."` 是个占位。
- 32 位 ISO 仍走 `KIOSK.EFI`（32 位内核没搬桌面）——方案 A 只动了 64 位主线。

---

## 2026-12-20 (晚·返修) · v1.4.1 返修 — KIOSK ASCII 改 8x16 半角字模（英文不再稀疏）🚧

> 输入：`shared-1798a8a7.gz`（`dracokn-v1.4.1-changed-src`，3 个文件）。
> 已合并到工作区 + 重建 32/64 位 ISO + QEMU 截图验证。

### 返修改了什么

| 文件 | 改动 |
|---|---|
| `boot/efi/kiosk.c` | **ASCII 改走 8x16 半角字模**（`draw_glyph8`，`KIOSK_ASCII_BIT[95][16]`，每行 uint8_t）；`draw_text` 改为 ASCII 步进 8px、CJK 步进 16px；`text_width` 同步；状态条左侧改 `text_width(nm[i])` 动态算 |
| `boot/efi/kiosk_cjk.h` | 拆成两张表：CJK `KIOSK_CJK_BIT[N][16]`（6768 字，只有非 ASCII）+ ASCII `KIOSK_ASCII_BIT[95][16]`（0x20..0x7E）。CJK 源仍思源黑体；ASCII 源 Noto Sans Mono Bold 13px |
| `tools/gen_kiosk_cjk.py` | 新增 `render_ascii()`（8x16，固定原点不居中）、`find_ascii_font()`、ASCII 字体候选（NotoSansMono → DejaVuSansMono → web/fonts/UbuntuSansMono-Bold） |

### ⚠️ 返修包里删掉了「按任意键退出 KIOSK」

- 我 v1.4.1 加的 `SIMPLE_INPUT_PROTOCOL` / `ReadKeyStroke` 退出逻辑 **被返修版删除**，
  KIOSK 恢复成 `while (1) pause` 常驻（与 v1.3.5 语义一致）。
- 结果：**64 位 ISO 进 KIOSK 后，64 位内核 + HTML 控制面永远进不去**
  （`x64/bootx64_64.c` 的 `try_launch_kiosk()` 还在，但 KIOSK 不返回）。
- 32 位 ISO 同样常驻（`launch_desktop()` 跑完 KIOSK 才走内核）。
- **有待主人决定**：保持返修样（常驻）还是把「按键退出回落内核」补回来（64 位才用得到控制面）。

### 验证（QEMU/OVMF 1280×800）

- `clang ... kiosk.c` 编译通过（0 error）
- `sh x64/mkiso64.sh` / `sh scripts/mkiso.sh` 均 rc=0
- 64 位 ISO：`[desktop] launching…KIOSK.EFI → [kiosk] framebuffer ready`（截图：ASCII 紧凑、中文清晰、无裁切/叠字）
- 32 位 ISO：与 64 位 **同一张桌面截图（md5 相同 `61e13b1e…`）**
- 返修档 32/64 位 ISO 均 17:13 重建；`dist/DracoKN.iso` 35,919,872 B、`dist/DracoKN64.iso` 35,747,840 B

---

## 2026-12-20 (晚) · v1.4.1 — 带桌面的 ISO（32 位 + 64 位）+ 美化 HTML 桌面 + KIOSK 用思源黑体中文字形 ✅

> 状态：**已完工并发布 v1.4.1（prerelease / experimental，`.1 = 嵌套 GUI 实验版`）**。
> 由 Workbuddy 交付 `dracokn-html-font-package` 后合入，并补上 **64 位 ISO 的 KIOSK 集成**。

### 🔀 Workbuddy 交付（`shared-74634e05.gz` / `dracokn-html-font-package`）合入内容

| 文件 | Workbuddy 带的改动 |
|---|---|
| `boot/efi/kiosk.c` | 修 2 个遗留：① `[kiosk] framebuffer ready` 的 ConOut 输出**移到绘制之前**（不再盖画面）；② 右栏改 `Draco Star 2.0.0`（不再被裁） |
| `boot/efi/kiosk_cjk.h` | 字库 **151 → 6863 字**（ASCII + **GB2312 常用汉字 6763** + UI 文案），~942 KB |
| `tools/gen_kiosk_cjk.py` | 加 `gb2312_hanzi()`（区位码解码生成 6763 字）、`--level full|core`、`find_font()` 多路径查找 + `KIOSK_CJK_FONT` 覆盖 |
| `web/*`、`scripts/build_terminal.py` | 与工作区一致（未改） |
| `preview-desktop.png` | 浏览器端桌面预览（1440×900） |

### 🚀 本轮新增：64 位 ISO 也有桌面（KIOSK）

> 主人提醒：主线已迁 64 位，带桌面的 ISO 不能只在 32 位。

- `x64/bootx64_64.c`：`EFI_BOOT_SERVICES` 补 `LoadImage/StartImage` 原型；新增 `try_launch_kiosk()` —
  在 ESP 上找 `\EFI\AAROS\KIOSK.EFI`（或 `\EFI\BOOT\KIOSK.EFI`）→ `LoadImage(SourceBuffer)` → `StartImage`；
  KIOSK 退出/不存在 → **回落 ELF64 内核**（原有流程不动）
- `x64/mkiso64.sh`：编译 `KIOSK.EFI` → ESP 的 `/EFI/AAROS/KIOSK.EFI`；把 `web/aaros-terminal.html`
  作为 `/boot/aaros.html` 放进 ESP（KIOSK 读它）；ESP 加 `/EFI/AAROS` 目录
- `boot/efi/kiosk.c`：补 `SIMPLE_INPUT_PROTOCOL`，等待循环改为 `ReadKeyStroke` 轮询 —
  **按任意键退出 KIOSK** → bootloader 接着走内核

### ✅ 验证（QEMU/OVMF，1280×800）

- **64 位 ISO**：`BOOTX64.EFI → [desktop] launching … KIOSK.EFI → [kiosk] framebuffer ready`（桌面截图：思源黑体中文清晰，无叠字、无裁切）
  → 按 `x` → `[desktop] kiosk exited, falling back to ELF64 kernel` → `DracoKN v0.1 x86-64 Long Mode` → `Ada/Rust/ASM` 全通 → `HTMLCTL parsed 10 data-cmd`，**0 panic**
- **32 位 ISO**：`KIOSK.EFI` → 按 `x` → 回落 32 位内核（`RUST init OK` → Ada 演示 → `handing control to HTML panel`）
- `check-serial.sh`：**OK 58 行**（`dist/dracokn.bin` md5 `0a7dbab9…`）
- `dist/DracoKN64.iso` 35,747,840 B（BIOS+UEFI 双引导；ESP 含 BOOTX64.EFI 6656 / KIOSK.EFI 270336 / dracokn64.bin 981080 / aaros-control.html / aaros.html 339995）
- `dist/DracoKN.iso` 35,915,776 B（32 位，BIOS+UEFI，KIOSK）
- ISO 内 `KIOSK.EFI` md5 与 `x64/build/efi/KIOSK.EFI` 一致（`012dbd01…`）

### 一、这一轮做了什么

| 文件 | 改动 |
|---|---|
| `web/index.html` | 全新「桌面」外壳：顶部面板（logo/标题/菜单 终端·内核·包·星座/架构 pill/身份 pill/时钟）、带信号灯的窗口标题栏、侧边卡片（系统/快捷/状态条）、底部 Dock；`<pre id="kiosk" style="display:none">` 给 KIOSK 读的干净首屏文本 |
| `web/style.css` | 重写：深海极光主题 v2（`#stars` 星空 canvas、网格遮罩、vignette、玻璃拟态卡片、圆角荧光边框、pill 徽章、进度条式 meter） |
| `web/app.js` | 新增 `initClock()`（顶栏时钟）、`initStars()`（canvas 星空 + 天龙座连线，30fps）、`initMenus()`（顶栏菜单可点，跑 `dracokn`/`dra list --all`/`ky`）；`renderPrompt()` 同步顶栏身份 pill 与标签页标题；重写 `boot()`：新 ASCII 框 banner（**纯 ASCII 保证等宽对齐**）+ 20 格进度条 `[boot] ████ ✔ 100%`；启动完 `term.scrollTop=0` |
| `scripts/build_terminal.py` | **新增**：把 `index.html + style.css + app.js + fonts/UbuntuSansMono-Bold.ttf(base64)` 合成单文件 `web/aaros-terminal.html`（= ISO 里的 `\boot\aaros.html`，KIOSK 读它）→ 改完 web 源文件后跑一次 `python3 scripts/build_terminal.py` |
| `boot/efi/kiosk.c` | **大改**：从「顶部条+纯文本」变成完整桌面 —— 渐变背景 + 星点（LCG 伪随机）+ 天龙座连线；顶部面板；圆角+发光窗体（标题栏/信号灯/路径）；右侧三张卡片（系统/快捷/状态条）；底部 Dock；中文 UI 标签。新增 UI 原语：`vgrad`、`round_rect`、`round_frame`、`glow_rect`、`dot`、`draw_stars`、`draw_draco`、`isqrt_`。**删除**旧 8x8 `FONT8`/`put_ascii`；`draw_text` 改为 UTF-8 解码 → 查表画 16x16 思源黑体点阵；`text_width()` 量宽 |
| `boot/efi/kiosk_cjk.h` | **新增（自动生成）**：151 个字形 = ASCII 0x20..0x7E + KIOSK 文案 CJK。16x16 点阵，**`uint16_t KIOSK_CJK_BIT[N][16]`**（每行 16 bit，bit15=最左），`KIOSK_CJK_CP[]` 升序码点表（二分查找）。来源：`NotoSansCJK-Regular.ttc` index 2 = **Noto Sans CJK SC（思源黑体）**，SIL OFL 1.1，© 2014-2021 Adobe |
| `tools/gen_kiosk_cjk.py` | **新增**：Pillow 从思源黑体栅格化生成上面的头文件（`--extra` 可加字）。自动收集 `kiosk.c` 字符串字面量 + `web/index.html` 的 `<pre id="kiosk">` 里的字符 |
| `boot/efi/kiosk.c` `extract_kiosk_pre()` | 新增：优先读 HTML 里 `<pre id="kiosk" ...>` 原文（保留换行，跳过注释里的同名示例）；找不到才回落 `html_to_lines` |
| `web/aaros-terminal.html` | 由 build_terminal.py 重新合成（339 KB） |

### 二、踩坑（重要）

- **`0x80 >> c` 在 Python 里 c≥8 时是 0** → 16 列只有左 8 列有 bit → 字形只剩左半。
  必须用 **`0x8000 >> c`** 并让 C 侧用 `uint16_t` 行。这就是「字形像被切一半」的根因。
- **KIOSK 的 `extract_kiosk_pre` 第一版匹配 `<pre id="kiosk">`（无属性）** → 实际是
  `<pre id="kiosk" style="display:none">` → 匹配失败回落到 html_to_lines → 满屏 JS 噪音。
  已改为匹配 `<pre id="kiosk"` 前缀并跳到 `>`，且**跳过 `<!-- ... -->` 注释**（注释里有同名示例文字）。
- 浏览器会**缓存 `app.js`**（`minis://` 资源也缓存）→ 调试时给 `<script src="app.js?v=N">` 加 query 破缓存；现在 index.html 里是 `app.js?v=5`。
- **等宽字体里 `═ ║ ┌ ┐ ╭` 等框线字符是「歧义宽」**（east-asian-width=A）→ 在无 CJK fallback 时宽度不稳、框歪。**banner 用纯 ASCII `+ - |` 才对齐**。
- 思源黑体 15px 字形最大宽 15px，放进 16x16 框里刚好；Pillow 渲染时要按 `textbbox` 居中：
  `x=(16-w)//2-bb[0]`, `y=(16-h)//2-bb[1]`。
- KIOSK 是裸机 UEFI，**没有 libm** → 圆角用整数 `isqrt_()`，别用 `__builtin_sqrt`。
- 屏幕截图：QEMU `-monitor stdio` 下 `screendump /tmp/x.ppm`，Pillow 转 PNG。OVMF 启动到 KIOSK 大概 15–16s，sleep 16 再 dump 才稳。

### 三、验证状态

| 项 | 结果 |
|---|---|
| `clang -target x86_64-unknown-windows ... kiosk.c` | 通过（2 条既有 warning：`struct SIMPLE_FS_HDR` 声明可见性） |
| `sh scripts/mkiso.sh` | 通过，`dist/DracoKN.iso` ~35.7 MB（BIOS+UEFI 双引导） |
| QEMU+OVMF 启动 → KIOSK 桌面 | **中文显示正常（思源黑体点阵）**：终端/内核/包/星座、系统/发行版/架构/包管理、快捷/状态/就绪 都清晰可读；正文是 `<pre id="kiosk">` 的干净首屏（15 行） |
| 浏览器看 `web/index.html` | 新桌面（顶栏/星空/玻璃卡片/进度条/banner）已截图确认 |
| `web/aaros-terminal.html` 单文件 | 已由脚本重建（与 index.html 同款） |

### 四、收尾清单（✅ = 已解决）

1. ~~`[kiosk] framebuffer ready` 的 ConOut 输出叠在 framebuffer 上~~ → ✅ Workbuddy 已移到绘制之前
2. ~~16px 等宽字模偏宽，右栏/底部被裁~~ → ✅ Workbuddy 改 `Draco Star 2.0.0` 缩短
3. 顶部菜单「内核/包/星座」仍静态（KIOSK 无输入循环处理菜单）——留作装饰
4. 「14:00」时钟写死（可加 CMOS 读，参考 `htmlctl.rs`
   `cmos_read`）——留待下一版
5. `<script src="app.js?v=5">` 的 `?v=` 是破缓存用的，留着无害
6. ✅ 32 位 `dist/dracokn.bin` 过 `check-serial.sh`（58 行一致），32 位 ISO 含新 KIOSK
7. ✅ **v1.4.1 已发**（prerelease / experimental）：资产 `DracoKN64.iso`（64 位 Long Mode + KIOSK 桌面）、
   `DracoKN.iso`（32 位，含 KIOSK 桌面）、`dracokn64.bin`、`dracokn.bin`
8. ✅ 已 push（Git Data API）
9. 文档：README 中英文各补 v1.4.1 段（桌面 / 思源黑体 / KIOSK 重绘）；`thanks` 已含 Noto Sans CJK (SIL OFL 1.1) 一行（`kernel/dracokn.rs`）

### 五、注意（下一版别再踩）

- **64 位 ISO 的 KIOSK 是「先桌面、按任意键后回落内核」**：`x64/bootx64_64.c` 的
  `try_launch_kiosk()` 在打开 fs 之后立刻 LoadImage+StartImage；KIOSK 不退出则内核永远不跑。
  退出靠 `ST->ConIn->ReadKeyStroke` 轮询（`kiosk.c` 末尾）。
- 改了 `kiosk.c` 文案 → 先 `python3 tools/gen_kiosk_cjk.py`（现在默认含 GB2312 6763 字，
  一般新字都在），再 `sh x64/mkiso64.sh` + `sh scripts/mkiso.sh`。
- Workbuddy 的 `gen_kiosk_cjk.py` 会先找字体（`/usr/share/fonts/opentype/noto/...` 等 4 个路径 +
  `KIOSK_CJK_FONT`）；沙箱里是 `/usr/share/fonts/noto/NotoSansCJK-Regular.ttc`（第 2 个候选）。

---

## 2026-12-20 · v1.4.0 验证 + 修复 + 发布（64 位 Long Mode + HTML 控制面）✅

> 输入：上传归档 `shared-822c9a63.gz`（= `DracoKN-64bit`，含 x64/ 迁移 + htmlctl）。
> 结论：验证发现 5 个问题 → 全部修复 → QEMU/OVMF 实测通过 → 发布 **v1.4.0**。

### 一、上传包验证（发现的问题）

| # | 问题 | 证据 | 修复 |
|---|---|---|---|
| 1 | **64 位沙箱不可复现构建**：`x64/build64.sh` 用 `--target x86_64-unknown-linux-gnu`（沙箱没装该 rust-std）、`gcc` 直编 Ada（aarch64 沙箱只出 AArch64 目标） | 运行即 `can't find crate for core` / `EM: 183` 错 | `x64/build64.sh` 重写：自动探测 `NATIVE=1/2`；`NATIVE=2` 用 **x86_64 的 gnat1 经 `qemu-x86_64`**（`scripts/x64gnat/get-x64gnat.sh`）+ Rust **`x86_64-unknown-none`** sysroot。两次构建 md5 一致 |
| 2 | **64 位 ISO 只有 UEFI 引导**（缺 BIOS El Torito）→ 与 v1.3.x 双引导约定不符 | `report_el_torito` 只有 UEFI 一条；SeaBIOS 报 `Could not read from CDROM (code 0009)` | `x64/mkiso64.sh` 加 `boot/eltorito.img` BIOS 入口 + 附 `boot/dracokn32.bin`；现在 BIOS 出 AAROS 横幅、UEFI 正常进内核 |
| 3 | **HTML 控制面的 `thanks` 命令是死的**：`dracokn_init` 启动时已打印并置 `THANKS_PRINTED=true`，`htmlctl` 再调 `dracokn_thanks()` 直接 return | QEMU 串口 `exec: [thanks]` 后无输出 | `dracokn.rs` 拆出 `dracokn_thanks_force()`（不看守卫）→ `htmlctl` 用它；实测重打 25 行鸣谢 |
| 4 | **64 位内核文字仍是 32 位口径**：`(expect 0x2BADB002)`、`[KERNEL] … i386 Multiboot ELF32` | QEMU 串口 | `cfg!(target_pointer_width="64")` 分支：64 位打 `0xAA64AA64` 与 `x86-64 Long Mode ELF64`（32 位 golden 不变） |
| 5 | **32 位 golden 回归**：`dracokn_init.adb` 把 `loop null` 改成返回、文案改 `handing control to HTML panel` → `tests/golden/serial-native.txt` 仍写 `idling.` | `check-serial.sh` FAIL | 更新 golden 末行；`NATIVE=2` 重建 32 位 → **OK: 58 行一致** |

其它：`.gitattributes` 加 `x64/** linguist-documentation` 与 build/obj/dist-iso export-ignore；`Makefile` 的 `run64` OVMF 路径可 `OVMF_CODE/OVMF_VARS` 覆盖；`pack.sh` 排除 `dist/iso` 并带上三份 HTML 报告；README 中英各加 v1.4.0 段。

### 二、修复后实测（QEMU 8.2 + OVMF）

- **64 位内核**：`dist/dracokn64.bin` 981,080 B（ELF64, entry 0x100000, `_start64`/`dracokn_init`/`draco_ada_boot`/`htmlctl_main` 齐）
- **UEFI 启动**：`BOOTX64.EFI → ELF64 Long Mode → Rust → Ada（AA55AA55 / 56088 / 15 / 144）→ [BOOT64] → HTMLCTL`
- **HTML 控制面**：`parsed 10 data-cmd controls`；`nic` → e1000 `52:54:00:12:34:56`；`version`/`calc`/`time`/`kbd`/`mem`/`thanks` 全部有输出；0 panic
- **BIOS 启动**：El Torito 横幅正常
- **32 位**：`NATIVE=2` 重建，`check-serial.sh` **OK 58 行**；`DracoKN.iso` 双引导回归（UEFI → KIOSK framebuffer ready；BIOS 横幅）
- **构建确定性**：`sh x64/build64.sh` 两次 → 同一 md5；32 位两次 → 同一 md5

### 三、发布

- GitHub `main` 原本 **没有** x64/、htmlctl、aaros-control、DracoKN64 文件（只有 32 位）。本次把整个 64 位工作推送上去
- 发布 **v1.4.0**（正式版，把 12-12 的预热 prerelease 转为正式）：资产 `dracokn64.bin`、`DracoKN64.iso`（BIOS+UEFI 双引导，**无 KIOSK.EFI / 无 /web** → 符合 `.0 = 纯 CLI`）
- 32 位 `DracoKN.iso`（带 KIOSK/web）不在 v1.4.0 资产里，保留在 v1.3.5

### 四、踩坑 / 备注

- 沙箱 `x86_64-unknown-linux-gnu` rust-std 装不上（rustup 下载超时）→ 用自带的 `x86_64-unknown-none`（裸机无 std，反而更合适）
- x86_64 gnat1 依赖 5 个 x86_64 so（isl/mpc/mpfr/gmp/zlib）**+ x86_64 的 musl**；不能混用 i386 包里的（会 Exec format error）
- 沙箱没有 `file` 命令 → `apk add file`（mkiso64.sh 要 `file -b` 打印 EFI 格式）
- `htmlctl` 的 `mem` 命令从固定地址 `0x7000` 读 BootInfo（bootloader 就是往那放的），换 mbi 地址要同步改

---

## 2026-12-19 (P0 回归修复) · Ada 阶段 panic 回归 → 修复 ✅

> Bug 报告（v1.3.3 之后的驱动更新引入 Ada panic）：**确认属实**。
> 根因不是驱动代码，而是**沙箱 NATIVE=0 (x86ify/VRF) 路径本身就坏**。

### 复现（本机 QEMU 实测）

| 内核 | 8 秒输出 | 可打印 | PANIC | unsafe precondition | 重启 |
|---|---:|---:|---:|---:|---:|
| v1.3.3 release binary | 3,264 B | 99.9% | 0 | 0 | 0 |
| 9827c77 / 6c697bd 的 `dist/dracokn.bin` | 3.3 MB | 1.8% | 3+ | 6+ | 15 |
| **v1.3.2 源码在沙箱重新 NATIVE=0 构建** | 6.0 MB | 1.9% | 6 | 12 | 30 |

第三行是关键：把 **v1.3.2 的源码**（没有驱动、没有 KIOSK）原样在沙箱里 NATIVE=0 构建，同样panic。
→ 说明是 **x86ify/VRF 直译路径 + 当前 GCC 14 (alpine aarch64) 不兼容**，
  v1.3.3 release 没崩是因为它用的是 **x86 窗口的 NATIVE=1 (`gcc -m32` 原生)** 构建。

### 根因

- NATIVE=1 的 `boot/ada_trampoline.asm` 是一个薄壳（不设 `%edi` VRF），只适用于原生 i386 Ada。
- NATIVE=0 的 x86ify 直译代码期望 `%edi` = `draco_vreg_area`（VRF 基址），
  必须用 v1.3.2 -era 的 **VRF trampoline**（`sub esp,0x200; mov edi,esp; ... vstack_top`）。
- 当前仓库的 trampoline 已被改成 NATIVE=1 版，NATIVE=0 路径进 Ada 时 `%edi` 是垃圾
  → 直译代码往随机地址读写 → 串口乱码 → 重启。

### 修复：NATIVE=2（沙箱内原生 i386 Ada）

沙箱的 `gcc-gnat` 只有 aarch64，但 i586 的 `gcc-gnat` apk 可以直接下载，
用 `qemu-i386` 跑 `gnat1` 就能产出**真正的 i386 汇编**（与 `gcc -m32` 等价）：

- `scripts/i386gnat/get-i386gnat.sh` — 下载 i386 gcc+gnat+musl+依赖 apk 到 `$X86GNAT_ROOT`
- `scripts/i386gnat/i386gnat.sh` — `qemu-i386 gnat1` 编译 5 个 Ada 单元 → `*.s`
- `scripts/build.sh` 新增 **`NATIVE=2`** 分支：i386gnat → clang as → 链接（无 frame.o），与 NATIVE=1 同样链路

```sh
sh scripts/i386gnat/get-i386gnat.sh                       # 一次性装 i386 gnat 工具链
NATIVE=2 RUSTC=/root/.rustup/toolchains/1.83.0-aarch64-unknown-linux-musl/bin/rustc sh scripts/build.sh
sh scripts/check-serial.sh tests/golden/serial-native.txt 8
```

### 修复后实测

| 检查 | 结果 |
|---|---|
| `check-serial.sh` | **OK: 58 行与 golden 完全一致** |
| 8 秒串口输出 | 2,550 B / 98.7% 可打印 / PANIC 0 / unsafe 0 |
| `-net none` / `-m 128` / `-smp 2` | 全部 0 PANIC |
| 重复构建 | 两次 md5 相同 `278392153027af4e8ee26a5e9d649782` |
| UEFI 链 (OVMF) | `BOOTX64 → KIOSK → framebuffer ready` 仍通过 |
| 驱动输出 | e1000 MAC `52:54:00:12:34:56`、kbd 8042 正常 |

### 其他

- `tests/golden/serial-native.txt` 已更新为新输出（含 `[DRV]` 五条线；`THANKS_PRINTED`
  让 Rust 阶段的 thanks 只打一次，Ada 阶段不再重复）
- `boot/ada_trampoline.asm` 保持 NATIVE=1 版（薄壳）；NATIVE=0 如要恢复使用需换回
  v1.3.2 的 VRF 版 trampoline（文件在 git 历史 `v1.3.2:boot/ada_trampoline.asm`）
- 结论：**沙箱内请用 `NATIVE=2`**。NATIVE=0 在 GCC 14 下不可用（VRF 直译脆弱）

---

## 2026-12-19 · 网卡驱动 + 键盘驱动(中文布局) + KIOSK HTML 桌面渲染 ✅

> 沙箱内 `NATIVE=0` 全量构建 + QEMU 实跑验证；提交 `9827c77` / `6c697bd`。

### 一、改动文件

| 文件 | 内容 |
|---|---|
| `kernel/drivers/mod.rs` | `pub mod nic; pub mod kbd;` |
| `kernel/drivers/nic.rs` | PCI 扫描 (`0xCF8/0xCFC`) → e1000/RTL8139/NE2000 识别；e1000 读 BAR0 `0x5400/0x5404` RAL/RAH 拿 MAC；ISA NE2000 `0x300` PROM 回退；导出 `draco_nic_init/present/id/name/read_mac` |
| `kernel/drivers/kbd.rs` | PS/2 8042 扫描码 (Set 1) → ASCII，Shift/CapsLock/Ctrl+Space 中英切换，GBK 双字节中文布局表 (ni→你 等 32 条)；导出 `draco_kbd_init/poll/take/cn_mode` |
| `kernel/dracokn.rs` | `#[path="drivers/mod.rs"] mod drivers;` + `print_nic_report()` / `print_kbd_report()`，在 thanks 前调用 |
| `boot/efi/kiosk.c` | 重写为 HTML→文本骨架渲染器：读 `\boot\aaros.html` → 去 script/style/标签 → 8x8 点阵字模画 ASCII、CJK 方块占位 → GOP framebuffer 1280x800；修正 `EFI_BOOT_SERVICES` 结构（补 `LocateHandle`，`LocateHandleBuffer` 在偏移 `0x138`）、`SIMPLE_FILE_SYSTEM_PROTOCOL` 补 `Revision` 字段、`EFI_FILE_INFO` 缓冲 256B |
| `boot/efi/desktop.c` | 修正 `EFI_BOOT_SERVICES` 偏移；`launch_desktop` 改为读 `\EFI\AAROS\KIOSK.EFI` 字节后 `LoadImage(SourceBuffer)` → `StartImage` |
| `dist/dracokn.bin` | 808,004 B（沙箱 NATIVE=0 + 驱动） |
| `dist/DracoKN.iso` | 35,602,432 B（含新 BOOTX64.EFI 6656B / KIOSK.EFI 8192B） |

### 二、实测输出（QEMU `-kernel ds/dracokn.bin -serial stdio`）

```
[DRV] net: found vendor=0x00008086 device=0x0000100E
[DRV] net: MAC 0x00000052:0x00000054:0x00000000:0x00000012:0x00000034:0x00000056
[DRV] kbd: 8042 ready (PS/2, Ctrl+Space = 中/英)
[DRV] kbd: 中文布局示例 ni->你  hao->好
```

UEFI 链（OVMF + `dist/iso/boot/efiboot.img`）：

```
AAROS desktop found -> launching WebKit kiosk UI
[desktop] launching AAROS kiosk UI
[kiosk] framebuffer ready, press any key to exit
```

VNC 截图确认：1280x800 深蓝底、顶栏 `AAROS KIOSK - HTML RENDERER`、正文是
`aaros-terminal.html` 剥出来的 HTML 文本骨架、底栏 `READY /./ * dra ins-desktop | rollback-desktop`。

### 三、踩坑

- `EFI_BOOT_SERVICES` 原结构缺 `LocateHandle` 槽 → `LocateHandleBuffer` 实际调到 `LocateDevicePath`，返回 `EFI_NOT_FOUND (0x8000000000000005)`。
- `EFI_SIMPLE_FILE_SYSTEM_PROTOCOL` 首字段是 `Revision` (UINT64) 不是函数指针 —— 少了它会把 Revision 当函数调 → `#UD`。
- `LoadImage` 的 `DevicePath` 不能传裸字符串，改传 `SourceBuffer` (ESP 读出来的 KIOSK.EFI 字节)。
- `EFI_FILE_INFO.FileSize` 在偏移 8 (低 32 位) / 12 (高 32 位)，缓冲给 256B。

### 四、下一步

- `dra ins-desktop` 的 `desktop-runner` 接口对接到 `KIOSK.EFI`（当前 KIOSK 固定读 `\boot\aaros.html`）
- `keyboard_loop()` 已写但尚未在 `dracokn_init` 后接入（需要先把控制权从 Ada 阶段拿回来）
- `dist/dracokn.bin.orig-sandbox-vrf` 是回归对照组，保留

---

## 2026-12-13 · 沙箱同步：交接包落地 + 原生内核在 AArch64 沙箱内复验 ✅

> 交接来源：主人上传 `shared-ece64655.zip`（Windows 侧 x86 窗口交付包 + GitHub main 全量源码）。
> 本条目是在 AArch64 沙箱里**读完全部日志后自己跑 QEMU 复核**的结果，不是转述。

### 一、这次同步落盘了什么

| 项 | 内容 |
|---|---|
| 工作目录 | `/var/minis/workspace/dracokn/`（整包用交接包源码覆盖；`dracostar/ web/ tools/ docs/ repo/` 均为 GitHub main 全量） |
| `PROGRESS.md` | 676 行完整版（含 12-13 x86 窗口章节）+ 本条 |
| `README-window.md` | 窗口交付说明（含修改清单 §五、目录结构 §六） |
| `docs/CONCLUSION-20261213-x86-window.md` | 窗口结论摘要 |
| `dist/dracokn.bin` | **原生 `-m32` 版**，773 KB，md5 `9c16af2e0a2b35c0935935aee813993d` |
| `dist/DracoKN.iso` | 原生版 ISO，33.9 MB，md5 `51b830967621931dea4915c5956800ca` |
| `dist/dracokn.bin.orig-sandbox-vrf` | 对照组（VRF 版，md5 `32e7ebbd06994b059b37ad4267153349`），保留做回归 |
| `logs/*` | 窗口全部日志 + 本次沙箱实跑的 `qemu-serial-native-sandbox-20261213.log` |

### 二、沙箱实跑复核（关键新增证据）

```sh
qemu-system-x86_64 -kernel dist/dracokn.bin -display none -serial file:/tmp/serial_native.log
```

- 输出 **77 行**，`grep -c 'M-'` = **0** ⇒ 零乱码；
- `Put_Hex` → `AA55AA55`；`Put_Int` → `56088 / 15 / 144` 全对；
- 无 `unsafe precondition`、无 `index out of bounds`、无 `'S'` 栈保护触发；
- **意义**：原生产物是纯 i386，在 AArch64 沙箱的 QEMU 里同样跑通 ⇒
  以后不必等下次 x86 窗口，沙箱内即可做回归。窗口结论从「单次强证据」升级为「可重复验证」。

### 三、沙箱做不了的事（交接边界，别再撞墙）

| 项 | 原因 |
|---|---|
| 重建 `dracokn.bin` | 沙箱 GNAT 只有 AArch64 后端；本地 Rust 是 `aarch64` musl 工具链、无 i686 target ⇒ `build.sh` 在本沙箱跑不通，只能拿 Windows 侧产物 |
| UEFI/OVMF 端到端 | 沙箱无 OVMF 固件，`BOOTX64.EFI` 仍未在真实 UEFI 硬件验证 |
| 任何需要 apk add 的 x86 交叉工具链 | PRoot 沙箱 |

### 四、本次发现的问题

1. **`thanks` 打印两次**（77 行里 AAROS THANKS 横幅出现两遍）。
   12-12 晚·12 在 `dracokn_init()` 末尾加了 `dracokn_thanks()`；12-13 窗口又在
   `dracokn_init.adb` 加了 `pragma Import (C, Thanks, "dracokn_thanks")` 并调用一次。两处叠加。
   建议：在 `dracokn_thanks()` 里加 `static mut PRINTED: bool` 守卫，谁调都只打一次（防任何路径重复），
   同时保留 Ada 侧调用以维持「Ada → Rust 回调」这条演示链。
2. **`dist/` 里旧沙箱版 `dracokn.bin`（md5 `32e7ebbd…`）被同名覆盖为原生版**，
   已在本地保留为 `dracokn.bin.orig-sandbox-vrf`，但 GitHub 上也应显式标注，避免用户下载到哪个版本说不清。

### 五、本次已顺手做的改动

| 文件 | 改动 | 状态 |
|---|---|---|
| `kernel/dracokn.rs` | `dracokn_thanks()` 前加 `static mut THANKS_PRINTED: bool`，函数体首行判重直接 return ⇒ 无论 Rust 阶段还是 Ada 回调都只打一次 | 源码已改；沙箱无 i686 rustc，**未编译验证**，下次 x86 构建时确认 |
| `scripts/check-serial.sh` | 新增：qemu `-kernel` 跑 `dist/dracokn.bin` → 去 CR → 与 golden 逐行 diff；命中 panic/乱码直接 FAIL | 已实测双向通过 |
| `tests/golden/serial-native.txt` | 77 行 golden 基准（取自本次沙箱实跑） | 已就位 |
| `dist/` | 恢复原生版 `dracokn.bin`（`9c16af2e…`）+ ISO（`51b83096…`）+ 对照组 `orig-sandbox-vrf`（`32e7ebbd…`） | 已校验 |

> ⚠️ 踩过的坑：`cp -a 源/. .` 会把源里的 `dist/` 一并覆盖，导致原生 bin 被同名 VRF 版顶掉。
> 以后往工作目录灌交接包时，**先灌源码、最后单独拷 `dist/`**，并用 `md5sum` 复核。

### 六、下一步（按优先级）

| 优先 | 动作 |
|---|---|
| P0 | ~~给 `dracokn_thanks()` 加只打印一次的守卫~~ ✅ 源码已加 `THANKS_PRINTED` 守卫（沙箱无法重编译，**待 x86 侧重打 bin/ISO** 后刷新 Release 附件与 SHA256） |
| P0 | ~~golden file + `check-serial.sh`~~ ✅ 已落地：`tests/golden/serial-native.txt`（77 行）+ `scripts/check-serial.sh`；实测原生版 OK，把 VRF 对照组换上即 FAIL（双向验证通过） |
| P1 | 执行第一段清理：删 `scripts/x86ify.py`（481 行）+ `boot/ada_frame.s` + `boot/vreg_defs.s` + `ada_trampoline.asm` 里的 VRF 注释；保留对照组二进制 |
| P1 | 第二段 2.7：`dracostar/lib/common.sh` 第 12–16 行 5 处 `${VAR//@ROOT@/$DS_ROOT}` 改 `sed`，让 dash 下 `pcore` 57/57 |
| P2 | CI 用 Ubuntu 24.04 runner 跑 `build.sh` + 串口 golden 比对（本沙箱代替不了） |

---
# 📋 三段式改进计划（交给 Claude 执行）

> 写作目的：把钱花在刀刃上。这份计划按「必须先做 → 再做 → 最后做」排序，
> 每一阶段都是**可交付、可验收**的单位，做完一段再付下一段的钱。
> 当前版本基线：`v1.3.3`（BIOS + UEFI 双引导已跑通；**Ada 阶段已修复，原生 `-m32` 编译后不再 panic**）。

## 总体判断（写在前面的最重要一句）

**DracoKN 的创新点（三语言接力 + VRF 静态转译）和它最大的技术债（Ada 阶段 panic）是同一件事。**
所有改进必须围绕这条主线，不要先去堆功能。

---

## ⏰ 时间窗口约束（2026-12-13 更新·最重要）

**只有 2026-12-13 一天能接触 x86 真机**，之后回到 AArch64 沙箱。

这决定了整个计划的执行策略：

| 结论 | 含义 |
|---|---|
| **机会只有一次** | 必须明天拿到「Ada 能否原生跑」的答案，否则这个结论永远拿不到 |
| **长期计划不能占用窗口** | 64 位迁移是长期目标，但**明天绝不动手**（做不完，还会把结论弄丢） |
| **明天唯一的战略目标** | 在 x86 上用 `gcc -m32` 原生编 Ada，跑 QEMU，看是否还 panic |

### 明天（唯一窗口）的优先级

| 优先 | 动作 | 目标 |
|---|---|---|
| **P0 必做** | 装 `gcc-gnat` → 改 `build.sh` 走原生 `-m32` → 链接 → QEMU | **拿到 Ada 崩溃/不崩溃的确定结论** |
| **P0 必做** | 把所有改动、构建日志、QEMU 原始输出打包带走 | 回家能继续 |
| **P1 尽量** | 在 x86 机上跑 `tests/pcore.sh` / `e2e.sh` | 沙箱结果不可信，趁真机跑出真结果 |
| **P1 尽量** | 记录 `gcc --version` / GNAT 版本 / 目录结构 | 回家复现用 |
| **P2 别做** | 64 位迁移、重写 `BOOTX64.EFI`、改 `common.sh`、写 `bridge.asm` | 与窗口无关，家里也能做 |

**执行顺序**：先跑 `scripts/x86-native-test.sh`（若存在），10 分钟出结论，再决定后面怎么走。

---

## 🩹 第一段：x86 原生 32 位验证（1–2 天，必须用上 x86 窗口）

**目标**：在原生 x86 环境下用 `gcc -m32` 编译 Ada，**排除 VRF 直译这个变量**，
判断 Ada 阶段 panic 到底来自转译器还是 Ada 源码本身。

> 改为「验证」而非「止血」：VRF 是最大的不确定因素，先把它拿掉，
> 才知道接下来的问题是不是真要修。

### 必做清单

| # | 动作 | 文件 | 验收 |
|---|---|---|---|
| 1.1 | 装 `gnat gcc-multilib`，验证 `gcc -m32 -c x.adb` 可用 | 系统 | 能生成 i386 `.o` |
| 1.2 | 改 `build.sh`：Ada 分支绕过 `x86ify.py`，直接 `gcc -m32 -O0 -gnatp` | `scripts/build.sh` | 不再调用 `x86ify.py` |
| 1.3 | 移除 VRF 依赖：删 `ada_frame.s`、`ada_trampoline.asm` 寄存器模拟、`vstack` | `boot/` | 链接通过 |
| 1.4 | 链接 + QEMU 实测 | `dist/dracokn.bin` | 拿到 Ada 阶段串口原始输出 |
| 1.5 | **记录结论**：崩 / 不崩，完整串口日志 | 本文件 | 决定后续路线 |

### 结论分支（明天出结论后按此走）

| 结果 | 含义 | 后续 |
|---|---|---|
| **不崩了** | VRF 确认是元凶 | 删除 `x86ify.py`（481 行）及所有 VRF 代码；本文件记录「VRF 已废弃」 |
| **仍然崩** | 问题在 Ada 源码（大概率 `Put_Int`/`Put_Hex`） | 定位到具体函数，读生成汇编，修 Ada 源码 |
| **编译不过** | GNAT `-m32` 环境有问题 | 记录错误，回家用 32 位容器再试 |

### ⚠️ 本段交付物**不能**宣称「Ada 可用**
只是把不确定性从「转译器」收窄到「Ada 源码」，且验证范围只有一次窗口。

### 历史假设（若明天原生编译成功，这三条**全部作废**——它们都是 VRF 的衍生物）

- 假设 A（cdecl 参数搬运缺失）：`bl` 直译成 `call` 没搬参数
- 假设 B（`%edi` VRF 基址被覆盖）：成本最低，10 行汇编可排除
- 假设 C（`vstack` 64 KiB 溢出）：写坏 `.bss` 里的 `ROW/COL`
- 假设 D（debug assertion 放大）：关闭断言只是止血，不解决内存破坏

## 🔧 第二段：分工重构 —— 让 Ada 只做驱动（约 1–2 周）

**目标**：把 Ada 从「跑逻辑 + 回调 Rust」改成「单向被 Rust 调用的驱动模块」，
**彻底消除 Ada → Rust 这条最难验证的路径**。

### 为什么这么改

| 现状 | 改后 |
|---|---|
| Ada 跑素数/Fib/格式化，需要回调 Rust | Ada 只做端口读写、位操作 |
| 需要 Ada → Rust 回调（崩的正是这条） | **Rust → Ada 单向调用** |
| 依赖 `Put_Int`/`Put_Hex` 的字符串格式化 | 不碰字符串，不需要格式化 |
| VRF 需要双向保护 `%edi` | 只需保证进入 Ada 时 `%edi` 正确 |

这个改法**同时解决了 P0 的一半**，因为最脆弱的那条路被删掉了。

### 必做清单

| # | 动作 | 文件 | 验收 |
|---|---|---|---|
| 2.1 | **写轮询版串口驱动**（`Interfaces.C` + `pragma Import`，不调 Rust） | `kernel/dracokn_uart.adb/.ads` | Ada 能独立 `Send(Byte)` / `Receive return Byte` |
| 2.2 | **写轮询版键盘驱动**（读 0x60 / 0x64 端口） | `kernel/dracokn_kbd.adb/.ads` | Ada 能读到扫描码 |
| 2.3 | **删除 Ada → Rust 回调**：移除 `dracokn_init.adb` 里的 `Rust_Alive`、`Thanks` 调用 | `kernel/dracokn_init.adb` | 调用图变成单向 |
| 2.4 | **`thanks` 改回只在 Rust 阶段输出一次**，不再靠 Ada 路径 | `kernel/dracokn.rs` | 串口只出现一次 |
| 2.5 | **`x86ify.py` 增加栈帧平衡校验**：统计每个单元的 `sub/add sp` 净变化，非零就报错 | `scripts/x86ify.py` | 不再静默生成破坏栈的代码 |
| 2.6 | **`boot/bridge.asm`**：为 Rust→Ada 调用提供 cdecl 搬运 stub（`x0..x3` ↔ 栈参数） | 新文件 | 标准化调用边界 |
| 2.7 | **bash → POSIX**：`dracostar/lib/common.sh` 里 5 处 `${VAR//a/b}` 改 `sed` | `dracostar/lib/common.sh` | dash 下能跑 |

### 关键设计约束（Claude 必须遵守）

- **Ada 只暴露纯函数**，内部**禁止**调用任何 Rust 符号
- **Rust 单向调用 Ada**，调用点集中在少数几个 wrapper 里
- 若本项目保留 VRF，则把它限制在「进入 Ada」这一个方向

### ⚠️ 顺带提醒
如果这一步没有做 2.1/2.2 就先去改调用约定，等于在不知道各环节是否依赖正确的情况下重建整条调用链。

---

## 🏗️ 第三段：64 位迁移 + OS 骨架（**长期计划**，1–3 个月）

> **定位：长期目标，不占用 2026-12-13 的 x86 窗口。**
> 明天只需为它做前瞻性准备（记录环境、保留 32 位可跑版本），不要动手实现。

**目标**：把 AAROS 从 32 位 i386 迁移到 **x86_64 Long Mode**，并在其上补齐操作系统骨架。

### 为什么 64 位

| 32 位现状 | 64 位后 |
|---|---|
| Ada 走 `gcc -m32` + VRF 直译 | **原生 64 位编译，VRF 彻底消失** |
| i386 保护模式 | x86_64 Long Mode |
| Multiboot 1（`0x1BADB002`） | **Multiboot 2**（`0xE85250D6`）或 Limine |
| 链接基址 `0x100000` | 可选高半区 `0xFFFFFFFF80000000` |
| `BOOTX64.EFI` 要切 32 位 | **不必切模式，直接跳 ELF64** |

### 3.1 骨架迁移（约 2–3 周）

| 阶段 | 内容 | 说明 |
|---|---|---|
| 3.1.1 | **Multiboot2 / Limine 骨架** | 换掉 Multiboot 1（64 位不支持） |
| 3.1.2 | **64 位入口 + 链接脚本** | 高半区可选，先做低地址更好调试 |
| 3.1.3 | **4 级页表 + GDT/IDT 64 位** | 64 位下必须第一天就有 |
| 3.1.4 | **Ada 原生 64 位** | `gcc -m64`，`pragma Import` 基本不改 |
| 3.1.5 | **Rust `x86_64-unknown-none`** | 移植 VGA/UART 逻辑 |
| 3.1.6 | **重写 `BOOTX64.EFI`** | 读 ELF64 → 退出 BootServices → 直接跳 |

### 3.2 OS 能力（约 1–3 个月，按阶段付费）

| 阶段 | 能力 | 依赖 | 里程碑 |
|---|---|---|---|
| 3.2.1 | **中断** | IDT、8259A/PIC、PIT | 定时器 tick 驱动，Ada 驱动可被中断调用 |
| 3.2.2 | **内存管理** | 页帧分配、堆分配器 | 能安全 `alloc/free` |
| 3.2.3 | **进程/线程** | TSS、上下文切换 | 协作式 → 抢占式多任务 |
| 3.2.4 | **系统调用** | syscall 入口、用户态 | Draco Star 命令真正跑在用户态 |
| 3.2.5 | **驱动补齐** | PS/2 键盘、ATA | 可交互 shell |

### ⚠️ 迁移时会失效/作废的资产

| 资产 | 状态 |
|---|---|
| `scripts/x86ify.py`（481 行） | **删除** |
| `boot/ada_frame.s`、VRF 寄存器模拟、`vstack` | **删除** |
| `boot/eltorito.asm`（BIOS 引导扇区） | **失效**，64 位不需要 16→32 位保护模式切换；交给 GRUB2/Limine 或直接放弃 BIOS 路径 |
| `boot/bridge.asm`（计划中的 2.6） | **不需要**，原生 ABI 直接对上 |

### 代码量估算

- 3.1.x：约 1500–2500 行（Multiboot2 头 + 入口 + 链接脚本 + 页表 + GDT/IDT + 移植 + 引导器）
- 3.2.x：另计，按阶段评估

### 可选：VRF 独立成研究项目

若想保留「跨架构编译」作为学术卖点，把它拆成独立仓库 `vrf-translator/`，
配 benchmark 与正确性测试，**不要和内核强耦合**——否则内核每个 bug 都先要排查是不是转译器造成的。

---

## 🎯 长期目标 · Draco Star 远程包仓库（2026-12-13 立项，**暂不开工**）

> 定位：Draco Star 从「工程内 `repo/` 本地目录」升级成「组织级远程仓库」。
> 主人已定：**仓库归属组织 `dracox-camelot`** → https://github.com/dracox-camelot
>
> 状态：**只立项、只定方向，未写一行业务代码**。等主人点名再做。

### 一句话目标

用户只要把 **`<pkg>.tar.dra.co`**（二进制包）**或**一个 **源码自编译脚本** 丢进组织仓库，
其他人执行 `dra pull <pkg>` / `dra install <pkg>` 就能拿到。

---

### 一、现状障碍（已核实到具体行号，不是猜的）

| # | 障碍 | 证据位置 |
|---|---|---|
| 1 | **`cmd_pull` 只会 `cp` 本地文件**，`REPO` 当目录用；`lib/common.sh` 留了 `https://repo.draco-star.org/stable` 缺省值却没有 curl/wget 分支 | `dracostar/bin/dra:337-355`、`lib/common.sh:22` |
| 2 | **`.pkg.tar` 后缀硬编码 4 处**，改用 `.tar.dra.co` 必须同步改 | `bin/dra:24`（`ds_template`）、`bin/dra:426`（`cmd_verify`）、`bin/dra:261`（`cmd_install_local`）、`cmd_pull` 里的 `*.pkg.tar` 通配 |
| 3 | **完全没有 build 阶段**：`ds_template` 只解包 + 补占位 shell，源码包无从下手 | `bin/dra:20-52` |
| 4 | **`files=` 缺失时自动造 shell 桩** —— 远程仓库一旦接入，用户会以为装上了，其实是假命令 | `ds_template` 里 `[ -f "$root/$f" ] || printf '#!/bin/sh ... > "$root/$f"` |
| 5 | **`arch=` 写死 `i386`**，无架构过滤能力 | `repo/*/pkg.info` |
| 6 | **无签名/信任链**：`cmd_verify` 只是「有 sha256 就比一下」，默认放行 | `bin/dra:420-433` |
| 7 | **索引靠人肉维护**：`index.list` 纯文本三列，多人上传必然打架 | `repo/index.list` |

### 二、已拍板的方向

1. **仓库 = 组织 `dracox-camelot`**，主分支放索引与元数据，包体走「分支 or Releases 二选一」（倾向 Releases，2 GB 上限 + 上传走 API 不与索引冲突）。
2. **包格式定名 `<pkg>.tar.dra.co`**（tar 按内容识别，扩展名只是约定），一次性改掉 4 处硬编码。
3. **源码包可自编译**：`pkg.info` 增加 `source=` / `build=` / `builddeps=`。
4. **索引自动化**：GitHub Actions 扫描包目录重建 `index.list`；本地侧 `dra publish` 复用 `scripts/api_push.py` 那套 Git Data API（PRoot 下 git 全挂时的唯一可行路）。

### 三、目录与元数据设计（草案，未落地）

```
dracox-camelot/                  ← 组织
└── repo/  (分支 main)
    ├── index.list               ← 自动生成
    ├── <pkg>/
    │   ├── pkg.info
    │   ├── <pkg>.tar.dra.co     ← 二进制包（或放 Releases）
    │   └── build.sh             ← 源码包自编译
    └── trusted.list             ← 允许进 rootfs 的签名者/包（可选）
```

`pkg.info` 草案：

```ini
name=fastfetch
version=1.0.0
arch=i386                      # i386 | x86_64 | any
description=系统信息展示
files=bin/fastfetch
sha256=…
source=https://…/fastfetch-1.0.0.tar.gz     # 有 source 无包体时走自编译
build=./configure --prefix=@ROOT@ && make && make install
builddeps=make,gcc
depends=
```

### 四、`dra` 需要新增/改造的能力

| 子命令 | 改动 |
|---|---|
| `dra pull [pkg...]` | 远端模式：按 `REPO` 前缀分流 `http(s)` → `curl -fL`；先拉 `index.list` 比对版本，只拉缺的包体 |
| `dra install` | 解包前严格校验 `files=` 清单，**不再造 shell 桩**；远程包 sha256 缺失直接拒绝 |
| `dra build <pkg>` | **新增**：有 `source` 无包体时，`curl` 源码 → 解到 `var/tmp/` → 跑 `build`（`@ROOT@` 展开为安装根）→ 产出 `CACHE/<pkg>/<pkg>.tar.dra.co` |
| `dra publish <dir>` | **新增**：读 `pkg.info` → `tar` 打包 → GitHub API 上传 → 触发索引重建 |
| `dra verify` | 改为**默认开启**，sha256 缺失即失败；预留签名位 |

### 五、必须回答的开放问题（做之前要定）

1. **信任模型**：谁能往组织里推包？全部包都进 rootfs 等于把 Ruler 权限外包。方案候选 ——（a）`trusted.list` 白名单；（b）Release 流程签名 + 公钥内置；（c）只允许组织成员推送 + `dra publish` 走 PR 审核。
2. **索引与包体谁先谁后**：Releases 上传成功才更新 `index.list`，避免索引指向不存在的包。
3. **缓存失效**：同版本重传（覆盖）时的处理策略（现在 `--clobber` 会静默换文件）。
4. **离线可复现**：`dra pull --lock` 生成锁文件，把 sha256 钉死，方便 CI 复现。
5. **`.tar.dra.co` 与 `.pkg.tar` 的兼容期**：是否双读一段时间，还是直接切换（建议直接切换，用户基数还小）。

### 六、执行顺序建议（分四步，每步可独立验收）

| 步 | 内容 | 验收 |
|---|---|---|
| **S1** | 后缀统一 `.tar.dra.co` + `dra pull` 远端模式（只拉索引和包体，不改打包格式） | 指向 `dracox-camelot/repo` 能 pull 到官方 demo 包 |
| **S2** | 索引自动化（Actions 重建 `index.list`）+ `dra publish` | 丢一个包进仓库，用户 `dra pull` 能拿到新版本 |
| **S3** | 源码自编译（`source`/`build` + `dra build`） | 只提交脚本即可安装 |
| **S4** | 信任链（sha256 强制 + 可选签名）+ `--lock` | `dra verify` 默认开、篡改包被拒 |

> **S1 不做完，S2/S3 都是在沙地上盖楼。**

---

## 📌 附带工程债（任何一段都该顺手清掉）

| 项 | 现状 | 应做 |
|---|---|---|
| `tests/ptools.sh` | 测的命令名 `draco-echo`/`draco-printf` **根本不存在**（实际叫 `eo`/`pf`） | 改正命令名，从干净临时目录跑 |
| CI | 无 | GitHub Actions 跑 `pcore/e2e/ptools`，全绿才允许合并 |
| 黄金输出测试 | 无 | 把「UEFI 引导 → Rust 阶段 → thanks」串口输出存为 golden file，每次构建比对 |
| Release 流程 | 一天内连发 6 个版本、靠覆盖资产修正内容 | 引入 CHANGELOG；SHA256 自动写入 notes |
| prerelease 标记 | v1.3.1/v1.3.2 挂着 prerelease | 稳定后可用的版本应取消该标记，让 `/releases/latest` 指向正确版本 |

---

## 🎯 给 Claude 的交接说明

### 时间窗口（最重要）

1. **2026-12-13 只有一天能接触 x86 真机。**
2. 当天的唯一战略目标是**拿到「Ada 能否原生跑」的确定结论**（第一段 1.1–1.5）。
3. **不要把 64 位迁移塞进这一天**——做不完，而且会把结论弄丢。

### 执行纪律

4. **先读上面「⏰ 时间窗口约束」**，再动手。
5. `PROGRESS.md` 下方按日期倒序记录了所有历史踩坑，**修改前务必对照**，避免重复。
6. 每次改动后必须：更新本文件 → 推送 GitHub → 若有 ISO 变化则更新 Release 资产。
7. **禁止**把 DracoKN 相关内容写入日记忆（用户明确要求）。
8. Ada 阶段目前是 `[PANIC]` 状态，这是**已知且正在修复**的问题，不要当作新发现的 bug。

### 关键判断

9. **VRF 假设 A/B/C/D 全部是转译器的衍生物**：原生编译一旦成功，这四条一起作废。
10. **64 位是长期主轴**，但它的价值在于「让 VRF 自然消失」，不是「一步解决所有问题」。

---

## 2026-12-13 · x86 真机窗口（Ubuntu 24.04 / WSL2 内核 6.18.58.1）

> 执行环境说明：窗口内的 x86_64 Linux 用户态使用 **Ubuntu 24.04 LTS（WSL2）**，
> 不是独立物理机安装，但 CPU/内核为真实 x86_64 原生执行，`gcc -m32` 为真机
> 32 位代码生成，满足「排除 AArch64→x86 直译变量」的目的。

### 环境记录（P1 要求）

| 项 | 版本 |
|---|---|
| OS | Ubuntu 24.04 LTS, x86_64 |
| gcc | 13.3.0 (Ubuntu 13.3.0-6ubuntu2~24.04.2) |
| GNAT | 13.3.0 |
| nasm / ld / objcopy | 系统 binutils（apt） |
| clang / lld-link | apt 版（用于 BOOTX64.EFI） |
| xorriso / mtools / dosfstools | apt 版 |
| QEMU | qemu-system-x86（apt） |
| /bin/sh | dash 0.5.12 |

> 差异提醒：沙箱是 Alpine AArch64（BusyBox ash + musl），这里是 glibc + dash。

### P0 1.1 — 原生 `-m32` 编译验收 ✅

- `gcc -m32 -c -gnatp -gnat2012 -gnatA -fno-pie -fno-stack-protector -fcf-protection=none x.adb`
  产出 `ELF 32-bit LSB relocatable, Intel 80386`。
- **5 个真实 Ada 单元（main / boot / init / sys / serial）全部原生编译通过**
  → 排除结论分支「编译不过」。

### P0 1.2 / 1.3 — 构建脚本与 VRF 移除 ✅

| 项 | 改动 |
|---|---|
| 1.2 | `scripts/build.sh` 新增 `NATIVE=1`（默认）分支：Ada 走 `gcc -m32` 直出 i386 `.o`，**不再调用 `x86ify.py`**；`NATIVE=0` 保留原沙箱直译路径作回退 |
| 1.3 | `boot/ada_trampoline.asm` 删除 VRF（0x200 字节 %edi 寄存器文件模拟）与 64 KiB `vstack`，`draco_ada_boot` 退化为薄壳直接 `call dracokn_boot_ada`；`ada_frame.s` 在原生模式下不再汇编 |
| 新增 | `scripts/x86-native-test.sh`：环境落盘 → 原生构建 → QEMU 串口落盘 → Ada 阶段判定 |

### 对照组 — 沙箱版（含 VRF）在真机 QEMU 下的原始症状 ⭐

把源码包自带的沙箱版 `dracokn.bin`（`md5 32e7ebbd…`，符号表含 `draco_vreg_area` /
`draco_vreg_setup` / `draco_vreg_restore`）在真机 QEMU 里跑一遍，**完整复现了
README / PROGRESS 里记录的「Ada 接手后刷二进制 + Rust panic」**：

```
[RUST] control -> Ada (asm trampoline)
…
+----------------------------------------------+
|        A A R O S   .   T H A N K S           |
+----------------------------------------------+
<Rust 的 thanks 横幅之后, 串口开始输出二进制乱码>
unsafe precondition(s) violated: ptr::read_volatile requires that the pointer argument is aligned and non-null
unsafe precondition(s) violated: ptr::write_volatile requires that the pointer argument is aligned and non-null  (kernel/dracokn.rs)
index out of bounds: the len is …
[RUST] ~ called from Ada: rust still alive ~
```

关键在于：**Rust 阶段（`_start → dracokn_init`）全部正常，问题恰好发生在
`call draco_ada_boot` 之后**。这是「VRF 直译污染了 Rust 运行时状态」的现场证据，
不是推理。

原始日志：`logs/qemu-baseline-vrf-sandbox.log`（316 行）。

### 1.4 / 1.5 QEMU 实测结论 — ✅ **不崩了（结论分支 A：VRF 确认是元凶）**

原生 `-m32` 构建的 `dist/dracokn.bin`（774 KB，符号表**无任何** `vreg`/`vstack`）
在 QEMU 下运行，串口输出共 **77 行，全部可读，零乱码**：

```
[RUST] init OK : serial(COM1 38400) + VGA(80x25)
[RUST] multiboot magic = 0x2BADB002  (expect 0x2BADB002)
[RUST] 12345 x 6789 = 83810205
[RUST] squares 1..8 = 1 4 9 16 25 36 49 64
[RUST] fibonacci: 0 1 1 2 3 5 8 13 21 34
[RUST] control -> Ada (asm trampoline)
----------------------------------------      ← 进入 Ada
+--------------------------------------+
|   D r a c o K N   K e r n e l        |
|   Ada x Rust x Assembly  ::  v0.1    |
+--------------------------------------+
[ADA]  Ada runtime online: primitives ready
[RUST] ~ called from Ada: rust still alive ~
[ADA]  Rust returned magic: AA55AA55      ← Put_Hex 正确
[ADA]  ASM draco_mul32(123,456) = 56088   ← Put_Int 正确
[ADA]  primes below 50 = 15               ← 计算正确
[ADA]  fibonacci(12) = 144                ← 计算正确
[ADA]  DracoKN kernel demo finished, idling.
```

**与对照组逐项对比**：

| 检查点 | 沙箱版（VRF 直译） | 原生 `-m32` |
|---|---|---|
| Rust 阶段 | ✅ 正常 | ✅ 正常 |
| 进入 Ada 后的串口 | ❌ 二进制乱码 | ✅ 纯文本 |
| `ptr::write_volatile` panic | ❌ 触发 | ✅ 无 |
| `index out of bounds` | ❌ 触发 | ✅ 无 |
| `__stack_chk_fail`（`'S'`） | ❌ 未见但状态已坏 | ✅ 未触发 |
| `Put_Hex` / `Put_Int` | ❌ 乱码 | ✅ `AA55AA55` / `56088` / `15` / `144` 全对 |
| Ada → Rust 回调 | ⚠️ 能到但伴随 panic | ✅ 干净 |

### ⚠️ 需要诚实标注的三点

1. **验证环境是 WSL2 的 Ubuntu 24.04，不是物理机裸装**。CPU 为真
   （13th Gen Intel i7-13700HX），`gcc -m32` 生成真 32 位代码，QEMU 为 x86 模拟
   （非 TCG 跨架构）。足以回答「是不是转译器的问题」，但**不等于**真机硬件验证。
2. **只做了一次窗口、一次运行**。这是「VRF 是元凶」的强证据，不是统计学结论。
3. **本次验证的 Ada 代码路径是 `dracokn_init` 的固定演示流程**，没有覆盖
   `Dracokn_Serial` 的全部分支。

### 按结论分支应做的清理（尚未执行，待确认）

PROGRESS.md 原文：「不崩了 → 删除 `x86ify.py`（481 行）及所有 VRF 代码；本文件记录『VRF 已废弃』」。

本次**故意没有删**，原因：
- 删除是不可逆操作，且沙箱侧的 `NATIVE=0` 回退路径还在用；
- 现阶段更有价值的是保留「对照组」（`dist/dracokn.bin.orig`）用于后续回归对比。

建议下一步（回家后）：
1. 若确认不再需要沙箱直译路径 → 删除 `scripts/x86ify.py`、`boot/ada_frame.s`、
   以及 `build.sh` 的 `NATIVE=0` 分支；
2. 把原生 `-m32` 构建接入 CI（Ubuntu 24.04 runner 即可，无需 AArch64 沙箱）；
3. 把本次的串口输出存为 golden file，作为回归基准。

---

### P1 — 真机跑 Draco Star 测试

| 测试 | bash 5.2.21 | dash 0.5.12 | 判断 |
|---|---|---|---|
| `tests/pcore.sh` | **57/57** | 第 3 节前中断（exit 67） | 仅解释器差异 |
| `tests/e2e.sh` | **27/27** | 第 1 项失败 | 仅解释器差异 |
| `tests/ptools.sh` | 3 项失败 | 3 项失败 | 已知坏测试（引用不存在的 `draco-echo`/`draco-printf`） |

**根因**：`dracostar/lib/common.sh` 使用 `${VAR//a/b}`（bash 专有），dash 报
`Bad substitution` → `ru Ruler` 失败 → 身份非 Ruler → `to`/`yo` 返回 67（预演模式）
→ `set -e` 终止。Alpine 的 BusyBox ash 恰好支持该语法，所以沙箱里一直是 57/57。

**结论**：真机上**未发现新的 Draco Star 缺陷**；唯一差异是 dash 兼容性，
对应「附加工��债」/ 第二段 2.7（`common.sh` 5 处 `${VAR//a/b}` 改 `sed`）。
`ptools.sh` 的失败与本次无关，维持原判。

### 📦 v1.3.3 发布封装

| 项 | 内容 |
|---|---|
| 版本定位 | 按「`.2`、`.3`… 修补/跨线」约定，`v1.3.3` 是 v1.3 线内的修补版 |
| 核心变更 | Ada 改原生 `gcc -m32` 编译，绕过 VRF 直译；Ada 阶段崩溃修复 |
| 文档 | README 中英文均已更新为 v1.3.3（Boot Notes / 概述 / 已知限制）；「Known Limitations」中 Put_Int/Put_Hex 一条标记为 **Resolved** |
| 产物 | `dist/dracokn.bin`（原生版）、`dist/DracoKN.iso`（BIOS + UEFI 双引导） |
| 校验 | ISO 内 `/boot/dracokn.bin` 与 `dist/dracokn.bin` MD5 一致（`9c16af2e…`） |

> 版本号不在代码里硬编码，`dra` 的 `2.0.0` 是**包管理器自身**版本，与发行版版本无关。

### 2026-12-13 · 已推送 GitHub + v1.3.3 预发布 ✅

| 项 | 结果 |
|---|---|
| main head | `1b1d7d074f89e4867fa6233422ecc81d0726f2bf`（140 个文件，目录结构已用 API tree 复核） |
| Release | https://github.com/Dracox-Mao/DracoKN/releases/tag/v1.3.3 （prerelease） |
| 附件 | `dracokn.bin` 791,832 B（sha256 `d1b8993a…`）、`DracoKN.iso` 35,581,952 B（sha256 `646f1922…`） |
| 归档 | `docs/README-2026-12-13-window.md`、`docs/RELEASE-v1.3.3.md`、`docs/RELEASE-v1.3.3-prerelease.md`、`docs/CONCLUSION-20261213-x86-window.md` |

**推送踩坑（下次直接用 API，不要再试 git push）**
1. PRoot 下 `git` 一碰就 `invalid mode for object creation: copy`；`pygit2` 任何 `clone/fetch` 都会被
   Minis 的 `l2s` shim 破坏 —— 生成 `refs/tags/.l2s.v1.0.0.lock0001` 这种非法引用，push 直接失败。
2. `pygit2` 低层写对象（`odb.write(2, ...)` / `odb.write(1, ...)`）是可靠的；**唯一可行路线**：
   本地 dulwich/pygit2 拼 commit → 用 **Git Data API**（`/git/trees` + `/git/commits` + `PATCH /git/refs/heads/main`）推。
3. API 的坑：`/git/trees` 里 `mode` 必须给 `"100644"` / `"040000"` 这种完整字符串，目录项 `type` 必须
   `"tree"`（写 `mode="040000", type="blob"` 会让 GitHub 返回 blob 400 字节的树字节流 —— 整个提交的目录全变成
   坏 blob）。写坏了也不要慌：重新 `POST /git/trees` 全量构造，再 `POST /git/commits`（parent 指向坏提交）
   + `PATCH refs` 覆盖即可自愈。
4. 脚本留存：`/var/minis/workspace/sync/{fixtree2.py,pushrpc.py}`。

---

## 2026-12-12 (晚·12) · 仓库可发现性基建（Explore / Trending 索引）

按「先做索引基础，不刷量」的原则，补齐了让仓库能被 GitHub 索引与推荐的基础设施。

### 已完成

| 项 | 内容 |
|---|---|
| **Topics** | 20 个：`ada` `rust` `assembly` `kernel` `operating-system` `bare-metal` `multiboot` `uefi` `x86` `x86-64` `i386` `cross-compilation` `aarch64` `transpiler` `osdev` `no-std` `gnat` `bootloader` `iso9660` `package-manager` |
| **About 描述** | `AAROS: a bare-metal OS running Ada, Assembly and Rust on one boot chain. DracoKN kernel, i386 Multiboot, UEFI + BIOS ISO.` |
| **Homepage** | 指向 `releases/latest` |
| **社交预览图** | `docs/social-preview.png`（1280×640，深色背景 + AAROS 标题） |
| **LICENSE** | MIT（含第三方字体声明：Ubuntu Font Licence 1.0 / SIL OFL 1.1） |
| **CONTRIBUTING.md** | 说明项目定位、如何报 bug（必须带 SHA256 + 完整串口日志）、PR 规范、测试命令、已知问题过滤 |
| **CODE_OF_CONDUCT.md** | 基于 Contributor Covenant 2.1 |
| **SECURITY.md** | 明确当前无安全边界，`Royal` 密码是彩蛋不是安全机制 |
| **Issue 模板** | `bug_report.md`（含已知问题过滤段）、`feature_request.md`（按层分类） |
| **PR 模板** | 验证清单 + host 环境声明 |
| **CI** | `.github/workflows/ci.yml`：shellcheck（advisory）+ Draco Star `pcore`/`e2e` 测试 |

> 手动步骤：**GitHub 不允许 API 设置社交预览图**，需要在
> Settings → General → Social preview 手动上传 `docs/social-preview.png`。

### 尚未做（需要真实增长，不能靠脚本）
- Trending 依赖相对增长速度 + fork/issue/讨论深度，无法人工制造
- 新仓库可能有未公开的冷启动门槛

## 2026-12-12 (晚·11) · v1.4.0 预热公告已发布

### 发布内容
在 GitHub Release 上发布了 **v1.4.0 预热公告**（标记 prerelease，无附件）：
- 标题：`🚀 AAROS v1.4.0 即将到来 — 解决 Ada + 升级 64 位`
- 地址：https://github.com/Dracox-Mao/DracoKN/releases/tag/v1.4.0

### 公告要点
1. **这是真正的 release**，不再是实验版
2. **第一件事：让 Ada 真的跑起来**
   - 诚实描述现状（串口刷二进制 + `write_volatile` panic）
   - 指出根因层次：VRF 直译是最大不确定性
   - 修法：原生 `gcc -m32` 编译，删除 `x86ify.py` 481 行 + VRF + vstack
3. **第二件事：升级 x86_64 Long Mode**
   - 列出 32→64 的对照表（Multiboot2、`x86_64-unknown-none`、高半区等）
   - 说明「64 位不是目的，只是让标准方式写 OS 成为可能」
4. **里程碑节奏表** + **删除资产清单**
5. **"期间你可以做什么"**：继续用 v1.3.2、关注 PROGRESS.md、提 issue

### 版本策略
- v1.4.0 = 正式版定位（与 `.0 = 纯 CLI` 的约定一致）
- 当前挂 prerelease 是因为内容还未实现，正式发布时改为稳定版
- 公告明确说「这是预热，不是发布内容」

## 2026-12-12 (晚·10) · v1.3.2 二次修复：UEFI ESP 真正跑通 ✅

### 根因链（两层）
1. **BusyBox `mkdosfs` 只支持 FAT32**，`-F 16` 参数被完全忽略
   → 8 MiB ESP 被格式化成「簇数 14336 的 FAT32」，低于规范下限 65525，**非法**
   → OVMF FAT 驱动拒绝挂载 → `BdsDxe: ... Not Found` → 转 PXE
   **修法**：`apk add dosfstools`，脚本里显式探测 `/sbin/mkfs.fat`（真正的 4.2 版）
2. **MBR 分区表反而害了 OVMF**
   → 带 MBR 的 8/32 MiB ESP 仍报 `Not Found`
   → 改成**纯 FAT16 superfloppy**（整盘无分区表）后一次通过

### 最终方案（`scripts/mkiso.sh`）
```sh
ESP_MB=32 ; ESP_SECTORS=$((ESP_MB*2048))
dd if=/dev/zero of=$FAT_IMG bs=512 count=$ESP_SECTORS
/sbin/mkfs.fat -F 16 -n "DRACO_EFI" $FAT_IMG     # 必须 dosfstools 版
mmd/mcopy ... ::/EFI/BOOT/BOOTX64.EFI ::/boot/dracokn.bin ...
cp $FAT_IMG $ISO/boot/efiboot.img               # 不写 MBR
```
打包后自动校验：FAT 类型 + 簇数 + `mdir` 能否读到 `BOOTX64.EFI`。

### 实测（QEMU + OVMF）
```
BdsDxe: loading Boot0001 "UEFI QEMU DVD-ROM QM00003"
BdsDxe: starting Boot0001 ...
DracoKN UEFI Bootloader (x86_64 -> i386 Multiboot)
AAROS desktop found -> launching WebKit kiosk UI
[desktop] no kiosk image found, falling back to CLI kernel
Kernel loaded. Exiting BootServices & switching to i386...
  +--------------------------------------+
  |  D r a c o K N   K e r n e l  v0.1   |
  +--------------------------------------+
[RUST] init OK ...
+----------------------------------------------+
|        A A R O S   .   T H A N K S           |
+----------------------------------------------+
```
✅ **UEFI 光盘引导端到端跑通**（此前一直未验证）。

### 同时修复
- **`thanks` 重复打印**：去掉 `dracokn_rust_alive()` 里的调用，只在 `dracokn_init()` 末尾输出一次。

### 仍未解决
- **Ada 交接阶段 Rust panic**：`ptr::write_volatile` 对齐/空指针断言失败
  （`kernel/dracokn.rs` VGA 写入路径）。推测 Ada VRF 直译污染了 `ROW`/`COL` 或 VGA 基址。
  现象：Ada 接手后串口继续刷二进制、VGA 停在 thanks 屏，符合已知限制但值得后续排查。

### 版本策略
**保留 `v1.3.2` 版本号，仅替换 Release 附件**（不新开版本）。

## 2026-12-12 (晚·9) · v1.3.1 反馈修复 + 内核内置 thanks

### 修复：问题 1 — BIOS 引导扇区被 boot-info-table 覆盖 ✅
**根因**：`xorriso -boot-info-table` 实际覆写 `0x08..0x3F`（**含 0x3F**，共 56 字节），
而 `eltorito.asm` 原本从偏移 0 起就放代码，紧接着的指令被覆盖 → SeaBIOS 卡死。

**修法**：引导扇区改为
```asm
start:
    jmp short real_start
    nop × 5
    ; 0x08..0x3F   boot-info-table 保留区
    times 71 db 0
    ; 0x4E 起才是真正的代码
real_start:
```
代码起点 `0x7C4E`，短跳目标精确对齐。

**实测**：
```
Booting from DVD/CD...
AAROS / DracoKN
Ada x Assembly x Rust

BIOS boot sector is informational only.
Boot with UEFI (EFI/BOOT/BOOTX64.EFI) or
```
✅ BIOS 引导恢复正常。

### 修复：问题 2 — EFI 启动项 / ESP 镜像 ⚠️部分
- **无法复现「没有 EFI 启动项」**：本地 `xorriso -report_el_torito plain` 始终显示两个启动项
  （BIOS LBA 1507 + UEFI LBA 67）。用户的 xorriso/QEMU 版本差异可能导致，但至少当前产出是对的。
- **ESP 升级**：`efiboot.img` 从「裸 FAT12 + 8 MiB 不足」改为
  **8 MiB FAT16 + MBR 分区表（类型 0xEF，起始 LBA 2048，14336 扇区）**，更兼容挑剔的 UEFI 实现。
- **待办**：仍需在真实 OVMF 环境完成一次 UEFI 光盘引导冒烟测试（沙箱内 OVMF 启动链不稳定）。

### 修复：问题 3 — Ada 阶段串口乱码（已知限制，确认不修）
- Rust 阶段完全正常；Ada 直译后 `Put_Int`/`Put_Hex` 因栈保护与描述符长度错位产生乱码。
- **对策**：把 `thanks` 调用**移出 Ada 路径**，改在 Rust 阶段末尾直接调用，保证一定能看到。
- README/notes 已写明「Ada 文本输出暂不稳定，属预期」。

### 新增：裸机内核内置 `thanks` ✅
`kernel/dracokn.rs` 新增 `dracokn_thanks()`（`#[no_mangle] extern "C"`）：
- 在 `dracokn_init()` 末尾（Rust 阶段）直接输出完整鸣谢
- 同时在 `dracokn_rust_alive()` 里也调用一次（Ada 回调时触发）
- Ada 侧 `kernel/dracokn_init.adb` 通过 `pragma Import (C, Thanks, "dracokn_thanks")` 声明并可调用

内容：发行版 / 内核 / 字体（Canonical + Noto）/ 开源项目清单 / **致谢 Dracox-Mao** / MIT 协议。

**实测输出（QEMU -kernel）**：
```
+----------------------------------------------+
|        A A R O S   .   T H A N K S           |
+----------------------------------------------+
[DISTRO] AAROS  =  Ada x Assembly x Rust OS
[KERNEL] DracoKN  -  i386 Multiboot ELF32
[FONT]   Ubuntu Sans Mono Bold 1.100 ...
[FLOSS]  binutils GCC GNAT rustc clang LLD nasm
[THANKS] Canonical (fonts) + all FLOSS projects
         and Dracox-Mao - who started AAROS, ...
[LICENSE] DracoKN / AAROS : MIT
```

### 问题 4 — 文档一致性 ✅
- README 顶部已加中英双语「引导方式说明」。
- **v1.3.2 Release notes 明确声明：v1.3.2 之前的版本无法从 ISO 直接启动**（见下方版本对照表）。

| 版本 | BIOS 光盘 | UEFI 光盘 | 开箱即用 |
|---|---|---|---|
| v1.3.0 | ❌ 卡 SeaBIOS | ⚠️ 未验证 | ❌ |
| v1.3.1 | ❌ 卡 Booting from DVD/CD | ⚠️ 未验证 | ❌ |
| **v1.3.2** | ✅ 正常打印横幅 | ⚠️ 待真机验证 | ✅ BIOS 可用 |

> 旧版本唯一可用的启动方式：`qemu-system-x86_64 -kernel dracokn.bin`

## 2026-12-12 (晚·8) · 版本号语义确立 + Dillo 渲染收尾

### 🔖 新增规范（已写入 `dracokn-dev` skill §3.5）
| 版本号 | 定位 |
|---|---|
| **`x.y.0`** | **纯 CLI 版** —— 内核 + Draco Star 命令 + 文本终端；**不打包** KIOSK.EFI / desktop.c / /web |
| **`x.y.1`** | **嵌套 GUI 实验版** —— 在 .0 基础上叠加图形实验，必须能干净回落 CLI |
| `.2`、`.3`… | 修补/跨线，需在 notes 里标明归属 |

效果：以后发 `.0` 是稳定可用的纯文本发行版，`.1` 才带 GUI 实验，用户按需下载。

### 本轮 Dillo 渲染成果（已完成并推送）
- **环境**：`apk add dillo xvfb imagemagick font-noto-cjk`，Xvfb `:99` + `dpid` + `~/.dillo/dillorc` 指定 Noto CJK。
- **新增 `web/aaros-dillo.html`**（5.9 KB）：纯块级 + CSS2 子集，无 flex/grid/定位。
  内容：启动链日志 → `dra list` → 权限拒绝 → `ruto` 提权 → `fastfetch` → `thanks`。
- **实测渲染**：中文正常、颜色分层正确、边框完整 → 截图存档 `docs/aaros-dillo-render.png`
- **已知坑表**：weston 不吃 FLTK / dpid 未起导致空白 / 中文需显式指定字体 / Dillo 不支持现代布局。

### 当前版本状态
- `v1.3.0` = 纯 CLI（含 Draco Star，无图形）
- `v1.3.1` = 嵌套 GUI 实验版（KIOSK.EFI + web/ + desktop.c + Dillo 精简页）← 当前最新
- 下一版若做纯 CLI 主线，应发 **`v1.4.0`**

## 2026-12-12 (晚·7) · Dillo 渲染路线通了 ⭐
**这是第一次在沙箱里真实看到 AAROS 终端被浏览器渲染出来。**

### 环境搭建（全部实测通过）
```sh
apk add dillo xvfb imagemagick font-noto-cjk
Xvfb :99 -screen 0 1280x800x24 &     # 关键：Dillo 是 FLTK/X11，不吃 weston
mkdir -p /root/.dillo && cat > /root/.dillo/dillorc <<EOF
font_serif="Noto Sans CJK SC"
font_sans_serif="Noto Sans CJK SC"
font_monospace="Noto Sans Mono CJK SC"
EOF
DISPLAY=:99 dillo -f -g 1280x800+0+0 file://.../aaros-dillo.html
DISPLAY=:99 import -window root shot.png
```

### 踩过的坑（重要）
| 坑 | 症状 | 解法 |
|---|---|---|
| weston 跑 Dillo | `Can't open display:` | Dillo 用 **FLTK/X11** 后端，不吃 Wayland → 改用 **Xvfb** |
| `dpid` 未起 | `can't start dpi daemon`、页面空白 | 先手动 `dpid &` 再起 dillo |
| 中文全是方框 | 汉字显示为 □ | 写 `~/.dillo/dillorc` 显式指定 `Noto Sans SC/SC Mono` |
| 全站 CSS 失效 | 侧栏、flex 布局整个塌掉 | Dillo 只吃 **CSS2 子集**：不能用 flex/grid/absolute/fixed |

### 新增 `web/aaros-dillo.html`（5.9 KB）
专门为轻量引擎写的精简版终端：
- 只用 **块级元素** + `table.kv` 做信息表，不用 flex/grid/定位
- `pre.banner` 画启动横幅，`.prompt` / `.out` + 8 种颜色类做输出分层
- 完整内容：启动链日志 → `dra list` → 权限拒绝 → `ruto` 提权 → `fastfetch` 天龙座 Logo → `thanks` 鸣谢
- **渲染结果**：中文正常、配色分层正确、边框完整（见 `/var/minis/attachments/aaros-dillo-render.png`）

### 结论
**Dillo 路线成立**：1.7 MB、纯 C、CSS2 子集、中文可解。是目前唯一在沙箱里真能出画的最轻引擎。
上内核的技术债：FLTK 要换成自绘 framebuffer，但 HTML/CSS 子集解析逻辑可以复用。

## 2026-12-12 (晚·6) · 渲染攻坚 + thanks 扩充
### 渲染实验（沙箱内全部实测）
| 方案 | 结果 | 原因 |
|---|---|---|
| `cage` + `epiphany`（headless） | ❌ | 无 DRM render node，`Failed to find any DRM render node` |
| `cage` + `weston` 同上 | ❌ | swapchain 分配失败，无实体输出 |
| `weston --backend=headless-backend.so --shell=kiosk-shell.so` | ✅ 合成器起来了 | `wl-s` socket + output enabled，但须单独装 `weston-backend-headless` 与 `weston-shell-desktop` |
| `grim` 截图 | ❌ | weston 不实现 `wlr-screencopy-unstable-v1` |
| `weston-screenshooter` | ❌ | `width > 0` 断言失败（headless 输出无有效 buffer） |
| `weston vnc-backend` | ❌ | Alpine 未提供 `vnc-backend.so`（只有 rdp） |
| `epiphany` 在 weston 下 | ⚠️ | 进程起来但不出窗口，`XdpPortal` (xdg-desktop-portal) 缺失导致崩溃 |

**结论**：沙箱（PRoot + 无 /dev/dri + 无 portal）本身不具备完整图形栈，WebKit 渲染无法在此验证。
真机需要有 DRM 显示 + portal + dbus 的完整用户态 —— 即 **Linux 发行版 + WebKit**，而不是塞进裸机内核。

### 新增文件
- `tools/aaros-webview.c`：最小 GTK3 + WebKit2GTK 全屏外壳（48 行），可在有显示的 Linux 上直接编译作 kiosk 前端。

### thanks 扩充
`thanks` 现覆盖：发行版 / 内核 / **图形 (KIOSK.EFI, cage, weston kiosk-shell, WebKit)** /
字体 (Ubuntu Sans Mono + Noto CJK) / **开源项目列表** / 工具链 / 致谢（含主人）/ 协议。

## 2026-12-12 (晚·5) · Kiosk 引导实验（真机 + 沙箱双验证）
- **真机侧**：新增 `boot/efi/kiosk.c` → `KIOSK.EFI`（**6.0 KB，合法 PE32+**）。
  - dump GOP（`Graphics Output Protocol`）的 framebuffer，画深海背景 + 顶部条 + 5x7 点阵标题/提示符；
  - 内置 A-Z / 0-9 点阵字形表，缩放 2x 绘制；
  - `desktop.c::launch_desktop()` 探测链路现在是：`\EFI\AAROS\KIOSK.EFI` → `\EFI\BOOT\KIOSK.EFI` → `WPE.EFI`，
    **第一个已经真实存在**，所以现在真机会真的拉起 kiosk 画面（不再是空探测）。
  - `mkiso.sh` 已把 `KIOSK.EFI` 同时放进 ISO `/EFI/AAROS/` 与 ESP `::/EFI/AAROS/`。
- **沙箱侧**：`apk add cage webkit2gtk-4.1 epiphany dbus font-noto-cjk` 实测
  - `cage -- epiphany <file://...>` 能起 wayland 会话（`wayland-0` socket 出现，`webkitgtk-6.0` 网络进程拉起），
  - 但 **headless 后端无 DRM 节点**（`Failed to find any DRM render node`）+ 无实体显示，无法截到画面；
    epiphany 因 `XdpPortal` (portal/dbus) 缺失最终 `exit=133`。
  - 结论：**级联依赖太重**（WebKit 109 MiB + portal + dbus + Xwayland + DRM），不适合塞进 32 位内核。
- **结论**：kiosk 路线可行但要拆两层 —— 内核/EFI 侧只负责「给出一块 framebuffer + 一个像素级外壳」，
  真正 HTML/CSS 渲染必须交给带完整用户态的镜像（如 Linux + WebKit），AAROS 现阶段保留 CLI 为主路径。

## 2026-12-12 (晚·4) · v1.3.1 GUI 嵌套实验版
- **版本**：`v1.3.1` — GUI 嵌套实验版（GUI embedding experiment）。
- **回滚**：`boot/eltorito.asm` 恢复为「告知版」引导扇区（打印横幅 + 提示用 UEFI/`qemu -kernel`），不再做读盘；
  `scripts/patch_boot.py` 删除，`mkiso.sh` 恢复单遍打包。
- **UEFI 桌面钩子**：`bootx64.c` 启动时先找 `\boot\aaros.html`，找到则调用 `desktop.c::launch_desktop()`
  尝试启动 `\EFI\AAROS\KIOSK.EFI`（或 `\EFI\BOOT\KIOSK.EFI` / `WPE.EFI`）作为 kiosk 图形桌面；
  找不到或退出后回落传统 Multiboot 内核 —— **桌面永远可选，CLI 永远在**。
- **会话启动器** `scripts/aaros-desktop.sh`：`--cli` 走经典 Draco Star，`--choose` 开机菜单，
  默认 `cage` + WebKit kiosk 加载 `web/aaros-terminal.html`。
- **ESP 内容**：`/EFI/BOOT/BOOTX64.EFI`、`/boot/dracokn.bin`、`/boot/aaros.html`、`/boot/aaros-desktop.sh`。
- **实测**：`BOOTX64.EFI` 编译为合法 PE32+（5.5 KB）；终端单文件版（含字体 base64）在浏览器中验证通过。
- **遗留**：BIOS 侧仍无完整加载器；`KIOSK.EFI` 尚未实现，`launch_desktop()` 找不到时会干净回落。

## 2026-12-12 (晚·3) · Ubuntu Sans Mono 字体 + `thanks` 鸣谢命令 + 单文件版
- **字体**：`web/fonts/UbuntuSansMono-Bold.ttf`（Ubuntu Sans Mono **Bold** 1.100，© Canonical Ltd.，**Ubuntu Font Licence 1.0**）。注意：该文件只覆盖 ASCII/Latin（1621 个码位），**不含 CJK**，中文仍回落到系统 CJK 等宽字体。
- **`thanks` 命令**：紫框横幅 + 鸣谢 AAROS 三语言 / DracoKN 内核 / Ubuntu Sans Mono 字体（含协议与链接）/ 工具链 / MIT 协议。
- **单文件打包**：`/tmp/bundle.py` 升级为**连字体一起 base64 内联** → `web/aaros-terminal.html`（320 KB，零外链，`document.fonts.check` 通过）。
- **ISO**：`/web/` 已含 index.html / style.css / app.js / aaros-terminal.html / fonts/。

## 2026-12-12 (晚·2) · AAROS 终端模拟器（纯前端 HTML）
- **新目录** `web/`：`index.html` + `style.css` + `app.js`（约 28 KB JS，零依赖、无后端）。
- **功能**：完整复刻 Draco Star 前端 —— 三语言启动横幅动画、三种提示符（`&` / `＊` / `≠`）、
  `ru` / `ru --R`（帝皇密码，错误 rc=77）/ `ruto`、`dra` 全套子命令（含依赖自动安装）、
  文件系/文本系/系统系/星座系命令、`fastfetch`（未安装时 rc=127 并提示安装）、`ky` 星点统计、命令历史（↑↓）、Ctrl-C / Ctrl-L。
- **验证**：`browser_use` 实测 `ruto dra install fastfetch` → `fastfetch` 天龙座 Logo 正常渲染；输入行换行与光标定位已修。
- **ISO**：`mkiso.sh` 新增打包 `/web/`；`DracoKN.iso` 现含 `README.md` + `repo/` + `var/dracostar/` + `web/`。

## 2026-12-12 (晚) · 恢复 Royal 帝皇密码等入口 + Draco Star 进 ISO
- **改动**：
  1. `dracostar/bin/ru`：恢复隐藏入口 `ru --R`（帝皇密码校验 sha256 前 16 位，错误返回 77），`stdin`/TTY 均可输入；`-l` 支持紧跟用户名（顺手修掉 `-l` 误吞参数的旧 bug）。
  2. `dracostar/lib/common.sh`：`ds_is_ruler()` 同时认可 `Royal` 身份。
  3. `dracostar/` 整套源码（49 个 bin + lib + etc + repo）纳入仓库。
  4. `scripts/mkiso.sh`：ISO 现在额外打包 `/repo/`、`/README.md`、`/var/dracostar/`（bin+lib+etc+repo）。
- **实测**：`ru --R` 正确口令 → Royal / 错误口令 → rc=77 / `ru -h` 不列 `--R`；`ruto` 与 `dra install fastfetch` 全流程通过；`tests/pcore.sh` 57/57、`tests/e2e.sh` 27/27。
- **遗留**：`tests/ptools.sh` 里 `eo`/`pf` 三项在非 TTY 管道下输出为空（与本次改动无关的既有问题，待查）。
- **ISO**：`dist/DracoKN.iso` = 4.2 MB（BIOS El Torito + UEFI `BOOTX64.EFI`）。

## 2026-12-12 · AAROS 命名确立、双引导 ISO 与文档/包更新
- **当前版本**：GitHub Release `v1.2.0`（commit `00b022e3b7fe`），快照 `/var/minis/shared/snapshots/dracokn-20261212.tar.gz`
- **完成事项**：
  1. 确立发行版名称为 **AAROS**（Ada × Assembly × Rust OS），内核为 **DracoKN**，包管为 **Draco Star (`dra`/`ru`/`ruto`)**。
  2. 重写英汉双语 `README.md`，补全三语言接力架构、VRF/x86ify 原理解析及应用前景。
  3. 新增 `.gitattributes` 过滤辅助脚本，修正 GitHub 语言统计占比。
  4. 新增 UEFI x86_64 引导器 `boot/efi/bootx64.c` -> `BOOTX64.EFI`，并升级 `scripts/mkiso.sh` 生成 BIOS (El Torito) + UEFI (`efiboot.img`) 双引导 `dist/DracoKN.iso`。
  5. 新增 `repo/fastfetch/`（`fastfetch.pkg.tar`，带无连线 `#` 天龙座星点 Logo，OS 显示为 `AAROS`），供 `dra install fastfetch` 自行安装。
- **已知问题 / 下一步**：
  - Ada 侧 `Put_Int`/`Put_Hex` 在 VRF 直译后仍偶发栈保护触发（`__stack_chk_fail`），后续可改为 Ada 计算 + Rust/汇编统一输出，或引入原生 `i686-elf-gnat`。
  - `BOOTX64.EFI` 在 QEMU OVMF 下已通过 PE32+ 格式校验与编译，后续可在真实 UEFI 环境或开启 OVMF 交互引导菜单进一步验证内核串口输出。
