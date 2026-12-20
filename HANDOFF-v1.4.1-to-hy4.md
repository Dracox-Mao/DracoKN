# DracoKN / AAROS v1.4.1 交接 Prompt（给 hy4）

> 用法：先读 `/var/minis/skills/dracokn-dev/SKILL.md`，再读本文。归档在
> `/var/minis/workspace/DracoKN-64bit-HTML控制内核-归档.tar.gz`（3.5 MB，解压到
> `/var/minis/workspace/dracokn/`）。

---

## 0. 一句话现状

**v1.4.0 已发布**（64 位 Long Mode + HTML 控制面，正式版）。
**v1.4.1 的代码已经写好、能编译、ISO 已出、QEMU 截图已验证，但还没 push / 没发 release**。
你接手的是 **v1.4.1 收尾**：修几处小问题 → 推送 → 发 **v1.4.1（experimental / prerelease，`.1 = 嵌套 GUI 实验版`）**。

---

## 1. 这一轮（v1.4.1）做了什么 —— 已在工作区里

### HTML 桌面美化（浏览器端 / WebKit kiosk 用）

- `web/index.html` — 重写为「桌面」外壳：顶部面板（AAROS logo、DracoKN 内核标题、菜单
  终端·内核·包·星座、架构 pill、身份 pill、时钟）、带红黄绿信号灯的窗口标题栏、右侧三张玻璃卡片
  （系统 / 快捷 / 状态条）、底部 Dock。
- `web/style.css` — 深海极光主题 v2：星空 canvas、网格遮罩、vignette、玻璃拟态、圆角荧光边框、pill、meter。
- `web/app.js` — 新增 `initClock()`（时钟）、`initStars()`（canvas 星空 + 天龙座连线 30fps）、
  `initMenus()`（顶栏菜单可点，跑命令）；`renderPrompt()` 同步顶栏 pill 与标签页标题；
  `boot()` 重写：**纯 ASCII 框** banner + 20 格进度条 `[boot] ████ ✔ 100%`；启动完 `term.scrollTop=0`。
- `scripts/build_terminal.py`（新）— 把 `index.html + style.css + app.js + fonts/UbuntuSansMono-Bold.ttf(base64)`
  合成单文件 `web/aaros-terminal.html`（= ISO 的 `\boot\aaros.html`）。
  **改完 web 源文件后要跑一次** `python3 scripts/build_terminal.py`。

### KIOSK（裸机 UEFI framebuffer 渲染器）

- `boot/efi/kiosk.c` — 从「顶部条+纯文本」升级为完整桌面：渐变背景 + 星点 + 天龙座连线；
  顶部面板；圆角发光窗体；右侧三张卡片；底部 Dock；**中文 UI 标签**（终端/内核/包/星座、系统、发行版、
  架构、包管理、快捷、状态、就绪 …）。
  - 新增 UI 原语：`vgrad` `round_rect` `round_frame` `glow_rect` `dot` `draw_stars` `draw_draco` `isqrt_`
  - **删掉**旧 `FONT8` / `put_ascii`；`draw_text` 改为 UTF-8 解码 → 查表画 **16x16 思源黑体点阵**；新增 `text_width()`
  - 新增 `extract_kiosk_pre()`：优先读 HTML 的 `<pre id="kiosk" ...>` 原文（保留换行、跳过注释），
    找不到才回落 `html_to_lines`
- `boot/efi/kiosk_cjk.h`（新，自动生成）— **151 个字形** = ASCII 0x20..0x7E + KIOSK 文案 CJK。
  16x16 点阵，`uint16_t KIOSK_CJK_BIT[N][16]`（每行 16 bit，bit15 = 最左），`KIOSK_CJK_CP[]` 升序码点（二分查找）。
  来源 **Noto Sans CJK SC（思源黑体，NotoSansCJK-Regular.ttc index 2）**，SIL OFL 1.1。
- `tools/gen_kiosk_cjk.py`（新）— Pillow 从思源黑体栅格化生成上面的头文件。
  自动收集 `kiosk.c` 的字符串字面量 + `web/index.html` 的 `<pre id="kiosk">` 字符；`--extra "文字"` 可加字。
  **改 kiosk.c 里的中文文案后，要重新跑** `python3 tools/gen_kiosk_cjk.py`（否则新字查不到，退化成方块）。
  之后重建 ISO。
- `web/index.html` 里新增 `<pre id="kiosk" style="display:none">`（浏览器不显示，KIOSK 读它的原文当首屏）。

---

## 2. 踩过的坑（别重踩）

| 坑 | 说明 |
|---|---|
| `0x80 >> c` (c≥8) 在 Python 里 = 0 | 16 列字形只有左 8 列有 bit → 「字形被切一半」。**必须 `0x8000 >> c` + C 侧 `uint16_t` 行** |
| `<pre id="kiosk">` 匹配失败 | 实际写的是 `<pre id="kiosk" style="display:none">`；且 `<!-- 注释 -->` 里有同名示例文字。`extract_kiosk_pre` 已改成匹配 `<pre id="kiosk"` 前缀 + 跳注释 + 跳到 `>` |
| 浏览器缓存 `app.js` | `minis://` 资源也缓存。调试时给 `<script src="app.js?v=N">` 改 N 破缓存（现在 index.html 里是 `app.js?v=5`） |
| 框线字符等宽不齐 | `═ ║ ┌ ┐ ╭` 是歧义宽（EAW=A），无 CJK fallback 时宽度不稳 → **banner 只用纯 ASCII `+ - |`** |
| 思源黑体 15px 最大宽 15px | 放 16x16 框刚好；Pillow 居中用 `x=(16-w)//2-bb[0]`, `y=(16-h)//2-bb[1]` |
| KIOSK 无 libm | 圆角用整数 `isqrt_()`，别用 `__builtin_sqrt` |
| 截图方法 | QEMU `-monitor stdio` 下 `screendump /tmp/x.ppm`，Pillow 转 PNG；OVMF 到 KIOSK 约 15-16s，sleep 16 再 dump |

---

## 3. 验证方法（都跑过，可复现）

```sh
cd /var/minis/workspace/dracokn
# 1) 编译 KIOSK（只要没 error 就行；2 条 SIMPLE_FS_HDR 的既有 warning 不用管）
clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector -fshort-wchar \
      -mno-red-zone -mno-stack-arg-probe -O2 -c boot/efi/kiosk.c -o /tmp/k.o
# 2) 重建 32 位 ISO（BIOS+UEFI 双引导，含 KIOSK + aaros-terminal.html 桌面）
sh scripts/mkiso.sh
# 3) QEMU OVMF 启动 -> 截图
cp /tmp/ovmf_vars.fd /tmp/v.fd
( sleep 16; echo 'screendump /tmp/k.ppm'; sleep 2; echo 'quit' ) | \
  timeout 45 qemu-system-x86_64 -m 512 \
   -drive if=pflash,format=raw,readonly=on,file=/tmp/ovmf_code.fd \
   -drive if=pflash,format=raw,file=/tmp/v.fd \
   -cdrom dist/DracoKN.iso -monitor stdio -serial file:/tmp/k.log -display none
python3 -c "from PIL import Image; Image.open('/tmp/k.ppm').save('/tmp/k.png')"
# 4) 浏览器看 HTML 桌面： minis://workspace/dracokn/web/index.html
# 5) 32 位 golden 回归: sh scripts/check-serial.sh tests/golden/serial-native.txt 12   -> OK 58 行
```

当前截图已确认：**中文正常显示（思源黑体点阵）**，正文是干净的 `<pre id="kiosk">` 首屏。

---

## 4. 交接收尾清单（要做的事）

1. **`[kiosk] framebuffer ready, press any key to exit` 叠在画面上**（画面中间一行白字）：
   这行是 `kiosk_main` 最后的 `ST->ConOut->OutputString(...)`，在**绘制之后**才打 → 盖在 framebuffer 上。
   **改成绘制之前打**（或删掉，只留串口）。
2. **16px 等宽字模偏宽**：右栏 `AAROS · Draco Star 2.0.0`、底部 `AAROS · DracoKN v0.1 · Draco Star 2.0.0`
   被右边裁；`快捷` 卡片里 ASCII 按钮（`dra link` / `fastfetch`）占位偏大。
   可选：ASCII 用 8px 宽（两张表）/ 缩短文案 / 调坐标。
3. 顶栏「内核/包/星座」只是静态文字（KIOSK 目前无输入循环）——可留；想可点要加键盘轮询
   （参考 `kernel/htmlctl.rs` 的 `poll_input`）。
4. 「14:00」是写死的——可加 CMOS 读（参考 `htmlctl.rs` 的 `cmos_read`）。
5. `<script src="app.js?v=5">` 的 `?v=` 破缓存用，可留可删。
6. 发 **v1.4.1（prerelease / experimental）**：资产 `DracoKN.iso`（32 位，带 KIOSK 桌面）
   + `dracokn.bin`。`.1 = 嵌套 GUI 实验版`。
   （v1.4.0 资产是 64 位的 `dracokn64.bin` + `DracoKN64.iso`，不要覆盖）
7. **推送**：PRoot 里 `git push` 不可用 → 用 `github-upload` skill 的 Git Data API 路线
   （模板 `/tmp/dkn_push_api.py`：dulwich 建本地库 → 只上传变化的 blob → POST tree → POST commit
   → PATCH `refs/heads/main`）。远端 main 现在是 `1e2285480`（v1.4.0 的 commit）。
8. 文档：README 中英文各补 v1.4.1 段（桌面 / 思源黑体 / KIOSK 重绘）；`thanks` 已含
   「Noto Sans CJK (SIL OFL 1.1)」一行（`kernel/dracokn.rs`），确认保留。
9. 做完按 skill 更新 `PROGRESS.md`（**不要写日记忆**）。

---

## 5. 关键文件速查

| 文件 | 作用 |
|---|---|
| `boot/efi/kiosk.c` | KIOSK UEFI 桌面渲染器（1630 行左右，含 16x16 字模绘制） |
| `boot/efi/kiosk_cjk.h` | 思源黑体 16x16 点阵表（自动生成，151 字） |
| `tools/gen_kiosk_cjk.py` | 栅格化生成脚本：`python3 tools/gen_kiosk_cjk.py` |
| `scripts/build_terminal.py` | 单文件 HTML 合成：`python3 scripts/build_terminal.py` |
| `web/index.html` / `style.css` / `app.js` | HTML 桌面源（浏览器） |
| `web/aaros-terminal.html` | 单文件版（= ISO 的 `\boot\aaros.html`），脚本生成，别手改 |
| `scripts/mkiso.sh` | 32 位 ISO（BIOS+UEFI，含 KIOSK/web） |
| `x64/build64.sh` / `x64/mkiso64.sh` | 64 位内核 / 双引导 ISO（v1.4.0 线） |
| `dist/DracoKN.iso` | 32 位（带 KIOSK 桌面）— v1.4.1 的候选资产 |
| `dist/DracoKN64.iso` / `dracokn64.bin` | 64 位（v1.4.0 已发） |
| `PROGRESS.md` 顶部 | 2026-12-20 (晚) v1.4.1 WIP 条目（同上内容） |
