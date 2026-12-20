// ============================================================
//  DracoKN - kernel/htmlctl.rs
//  HTML 控制面板 / 内核命令总线 (x86-64 Long Mode, no_std)
//
//  设计目标：让 HTML 真正"控制内核"——
//    1) bootloader ExitBootServices 前查询 GOP framebuffer 并把
//       \boot\aaros-control.html 读入物理内存，经 boot-info 传给内核；
//    2) 内核解析 HTML 里的 data-cmd / data-label 声明式控件；
//    3) 在 GOP framebuffer 上渲染控制面板（8x8 字模）；
//    4) 接受 PS/2 键盘与 16550 串口输入（上下选择 / 数字直达 / 回车执行）；
//    5) 把控件 cmd 分发到内核原生能力，结果回显 framebuffer + 串口。
//
//  HTML 只描述"有哪些按钮、按了发什么命令"，命令真正由内核执行。
//  这是安全的：HTML 是声明式控制面，不含可执行代码，无法越权。
// ============================================================

use core::ptr::{read_volatile, write_volatile};

// ---------------- boot-info (必须与 bootx64_64.c 布局一致) ----------------
#[repr(C)]
pub struct BootInfo {
    pub magic: u32,
    pub version: u32,
    pub fb_base: u64,
    pub fb_width: u32,
    pub fb_height: u32,
    pub fb_pitch: u32,
    pub fb_pixelformat: u32,
    pub html_base: u64,
    pub html_size: u32,
    pub reserved: u32,
}

// ---------------- 端口 I/O ----------------
#[inline(always)]
unsafe fn outb(port: u16, val: u8) {
    core::arch::asm!("out dx, al", in("dx") port, in("al") val, options(nomem, nostack));
}
#[inline(always)]
unsafe fn inb(port: u16) -> u8 {
    let v: u8;
    core::arch::asm!("in al, dx", out("al") v, in("dx") port, options(nomem, nostack));
    v
}

// ---------------- 串口输出 (独立实现，不依赖 dracokn.rs) ----------------
unsafe fn uart_putc(b: u8) {
    let mut guard: u32 = 0x100000;
    while inb(0x3F8 + 5) & 0x20 == 0 && guard > 0 { guard -= 1; }
    outb(0x3F8, b);
    outb(0xE9, b); // QEMU debug port
}
unsafe fn uart_puts(s: &[u8]) {
    for &b in s { uart_putc(b); }
}
unsafe fn uart_put_u32(mut v: u32) {
    if v == 0 { uart_putc(b'0'); return; }
    let mut buf = [0u8; 10];
    let mut i = 10;
    while v > 0 && i > 0 { i -= 1; buf[i] = b'0' + (v % 10) as u8; v /= 10; }
    while i < 10 { uart_putc(buf[i]); i += 1; }
}
unsafe fn uart_put_hex(v: u32) {
    const H: &[u8; 16] = b"0123456789ABCDEF";
    uart_puts(b"0x");
    let mut sh: i32 = 28;
    loop {
        uart_putc(H[((v >> (sh as u32)) & 0xF) as usize]);
        if sh == 0 { break; }
        sh -= 4;
    }
}
unsafe fn uart_put_hex2(v: u8) {
    const H: &[u8; 16] = b"0123456789ABCDEF";
    uart_putc(H[(v >> 4) as usize]);
    uart_putc(H[(v & 0xF) as usize]);
}

// ---------------- framebuffer 全局 ----------------
static mut FB: u64 = 0;
static mut FW: u32 = 0;
static mut FH: u32 = 0;
static mut FPITCH: u32 = 0;
static mut FPF: u32 = 0; // 0=RGB 字节序, 1=BGR 字节序

#[inline(always)]
unsafe fn put_px(x: i32, y: i32, rgb: u32) {
    if x < 0 || y < 0 || x >= FW as i32 || y >= FH as i32 { return; }
    if FB == 0 { return; }
    let addr = FB as usize + (y as usize) * (FPITCH as usize) + (x as usize) * 4;
    let r = (rgb >> 16) & 0xFF;
    let g = (rgb >> 8) & 0xFF;
    let b = rgb & 0xFF;
    let word = if FPF == 0 {
        // RGB: 低地址=Red
        (r) | (g << 8) | (b << 16)
    } else {
        // BGR: 低地址=Blue
        (b) | (g << 8) | (r << 16)
    };
    write_volatile(addr as *mut u32, word);
}

unsafe fn fill_rect(x: i32, y: i32, w: i32, h: i32, rgb: u32) {
    if FB == 0 || w <= 0 || h <= 0 { return; }
    let fw = FW as i32; let fh = FH as i32;
    let x0 = if x < 0 { 0 } else { x };
    let y0 = if y < 0 { 0 } else { y };
    let x1 = if x + w > fw { fw } else { x + w };
    let y1 = if y + h > fh { fh } else { y + h };
    if x0 >= x1 || y0 >= y1 { return; }
    let r = (rgb >> 16) & 0xFF; let g = (rgb >> 8) & 0xFF; let b = rgb & 0xFF;
    let word: u32 = if FPF == 0 { r | (g << 8) | (b << 16) } else { b | (g << 8) | (r << 16) };
    let base = FB as usize;
    let pitch = FPITCH as usize;
    let mut yy = y0;
    while yy < y1 {
        let rowp = base + (yy as usize) * pitch;
        let mut xx = x0;
        while xx < x1 {
            write_volatile((rowp + (xx as usize) * 4) as *mut u32, word);
            xx += 1;
        }
        yy += 1;
    }
}

// ---------------- 字模: 思源黑体 16x16 CJK + 8x16 ASCII (来自 kiosk_cjk.h) ----------------
#[path = "htmlctl_font.rs"]
mod font;

macro_rules! b { ($s:expr) => { $s.as_bytes() }; }

/// 8x16 ASCII 字形
unsafe fn draw_ascii8(c: u8, x: i32, y: i32, rgb: u32, s: i32) {
    if c < 0x20 || c > 0x7E { return; }
    let g = &font::ASCII_BIT[(c - 0x20) as usize];
    for r in 0..font::ASCII_GH {
        let bits = g[r];
        if bits == 0 { continue; }
        for col in 0..8i32 {
            if bits & (0x80u8 >> col) != 0 {
                fill_rect(x + col * s, y + r as i32 * s, s, s, rgb);
            }
        }
    }
}

/// 16x16 CJK 字形
unsafe fn draw_cjk16(g: &[u16; 16], x: i32, y: i32, rgb: u32, s: i32) {
    for r in 0..16usize {
        let bits = g[r];
        if bits == 0 { continue; }
        for col in 0..16i32 {
            if bits & (0x8000u16 >> col) != 0 {
                fill_rect(x + col * s, y + r as i32 * s, s, s, rgb);
            }
        }
    }
}

/// UTF-8 解码: 返回 (码点, 字节数)
fn utf8_decode(s: &[u8], i: usize) -> (u32, usize) {
    let b0 = s[i];
    if b0 < 0x80 { return (b0 as u32, 1); }
    if b0 & 0xE0 == 0xC0 && i + 1 < s.len() {
        return ((((b0 & 0x1F) as u32) << 6) | (s[i + 1] & 0x3F) as u32, 2);
    }
    if b0 & 0xF0 == 0xE0 && i + 2 < s.len() {
        return ((((b0 & 0x0F) as u32) << 12)
            | (((s[i + 1] & 0x3F) as u32) << 6)
            | (s[i + 2] & 0x3F) as u32, 3);
    }
    if b0 & 0xF8 == 0xF0 && i + 3 < s.len() {
        return ((((b0 & 0x07) as u32) << 18)
            | (((s[i + 1] & 0x3F) as u32) << 12)
            | (((s[i + 2] & 0x3F) as u32) << 6)
            | (s[i + 3] & 0x3F) as u32, 4);
    }
    (b'?' as u32, 1)
}

/// 文本宽度 (px): ASCII 8px, CJK 16px (与 draw_text 步进一致)
unsafe fn text_w(bytes: &[u8]) -> i32 {
    let mut w = 0i32;
    let mut i = 0usize;
    while i < bytes.len() {
        let (cp, n) = utf8_decode(bytes, i);
        i += n;
        w += if cp >= 0x20 && cp <= 0x7E { font::ASCII_GW } else { font::CJK_GW };
    }
    w
}

/// 统一 draw_text: ASCII 8x16, CJK 16x16; scale 放大
unsafe fn draw_text(bytes: &[u8], x: i32, y: i32, rgb: u32, scale: i32) -> i32 {
    let mut cx = x;
    let mut i = 0usize;
    while i < bytes.len() {
        let (cp, n) = utf8_decode(bytes, i);
        i += n;
        if cp >= 0x20 && cp <= 0x7E {
            if cp != b' ' as u32 { draw_ascii8(cp as u8, cx, y, rgb, scale); }
            cx += font::ASCII_GW * scale;
        } else {
            match font::cjk_lookup(cp) {
                Some(g) => draw_cjk16(g, cx, y, rgb, scale),
                None => { fill_rect(cx + 2, y + 2, 12 * scale, 12 * scale, rgb); }
            }
            cx += font::CJK_GW * scale;
        }
    }
    cx
}

// ---------------- HTML 控件解析 ----------------
const MAX_CTRL: usize = 12;
#[derive(Clone, Copy)]
struct Control {
    cmd: [u8; 16],
    cmd_len: usize,
    label: [u8; 40],
    label_len: usize,
}
const EMPTY_CTRL: Control = Control {
    cmd: [0; 16], cmd_len: 0, label: [0; 40], label_len: 0,
};
static mut CTRLS: [Control; MAX_CTRL] = [EMPTY_CTRL; MAX_CTRL];
static mut NCTRL: usize = 0;

fn ci_starts(h: &[u8], at: usize, pat: &[u8]) -> bool {
    if at + pat.len() > h.len() { return false; }
    for i in 0..pat.len() {
        let mut a = h[at + i];
        let mut b = pat[i];
        if a >= b'A' && a <= b'Z' { a += 32; }
        if b >= b'A' && b <= b'Z' { b += 32; }
        if a != b { return false; }
    }
    true
}

/// 从 HTML 抽取 data-cmd="..." 与其后最近的 data-label="..."
unsafe fn parse_controls(html: &[u8]) -> usize {
    let pat_cmd = b"data-cmd=\"";
    let pat_label = b"data-label=\"";
    let mut i = 0usize;
    let mut n = 0usize;
    while i + pat_cmd.len() <= html.len() && n < MAX_CTRL {
        if !ci_starts(html, i, pat_cmd) { i += 1; continue; }
        let cs = i + pat_cmd.len();
        let mut ce = cs;
        while ce < html.len() && html[ce] != b'"' { ce += 1; }
        let cmd_len = core::cmp::min(ce - cs, 15);
        // 找随后的 data-label
        let mut label_start = 0usize;
        let mut label_end = 0usize;
        let mut j = ce;
        while j + pat_label.len() <= html.len() {
            if ci_starts(html, j, pat_label) {
                label_start = j + pat_label.len();
                label_end = label_start;
                while label_end < html.len() && html[label_end] != b'"' { label_end += 1; }
                break;
            }
            j += 1;
        }
        let ll = if label_end > label_start { core::cmp::min(label_end - label_start, 39) } else { cmd_len };
        let c = &mut CTRLS[n];
        for k in 0..cmd_len { c.cmd[k] = html[cs + k]; }
        c.cmd_len = cmd_len;
        if label_end > label_start {
            for k in 0..ll { c.label[k] = html[label_start + k]; }
        } else {
            for k in 0..cmd_len { c.label[k] = html[cs + k]; }
        }
        c.label_len = ll;
        n += 1;
        i = if label_end > ce { label_end } else { ce + 1 };
    }
    NCTRL = n;
    n
}

// ---------------- 输入 (PS/2 + 串口) ----------------
// 返回规整字符: b'w'=上 b's'=下 b'\n'=执行 b'1'..'9'=直达
unsafe fn poll_input() -> Option<u8> {
    // 16550 串口: 测试脚本可通过 stdin 注入
    if inb(0x3F8 + 5) & 1 != 0 {
        let c = inb(0x3F8);
        if c == b'W' || c == b'w' { return Some(b'w'); }
        if c == b'S' || c == b's' { return Some(b's'); }
        if c == b'\r' { return Some(b'\n'); }
        return Some(c);
    }
    // PS/2 8042: 真实键盘
    if inb(0x64) & 1 != 0 {
        let sc = inb(0x60);
        if sc & 0x80 != 0 { return None; } // 松键
        return match sc {
            0x48 => Some(b'w'), // Up
            0x50 => Some(b's'), // Down
            0x1C => Some(b'\n'), // Enter
            0x02..=0x0A => Some(b'1' + (sc - 0x02)), // 1..9
            _ => None,
        };
    }
    None
}

// ---------------- 命令执行 (内核原生能力) ----------------
static mut SELECTED: usize = 0;
static mut RESULT: [u8; 80] = [0; 80];
static mut RESULT_LEN: usize = 0;

unsafe fn set_result(bytes: &[u8]) {
    let n = core::cmp::min(bytes.len(), 79);
    for i in 0..n { RESULT[i] = bytes[i]; }
    RESULT_LEN = n;
    RESULT[n] = 0;
}

unsafe fn cmos_read(reg: u8) -> u8 {
    outb(0x70, reg);
    inb(0x71)
}
fn bcd2dec(v: u8) -> u8 { ((v >> 4) * 10) + (v & 0x0F) }

/// 执行一条命令。cmd 来自 HTML data-cmd。
unsafe fn run_cmd(cmd: &[u8]) {
    uart_puts(b"[HTMLCTL] exec: ");
    uart_putc(b'[');
    for &b in cmd { uart_putc(b); }
    uart_puts(b"]\r\n");

    if cmd == b"version" {
        uart_puts(b"[KERNEL] DracoKN v0.1  x86-64 Long Mode  (Ada x Rust x ASM)\r\n");
        set_result(b"DracoKN v0.1 / x86-64 Long Mode / OK");
    } else if cmd == b"nic" {
        if crate::drivers::nic::draco_nic_init() == 0 {
            set_result(b"NIC: no card found");
            return;
        }
        let id = crate::drivers::nic::draco_nic_id();
        uart_puts(b"[NIC] vendor="); uart_put_hex((id >> 16) & 0xFFFF);
        uart_puts(b" device="); uart_put_hex(id & 0xFFFF); uart_puts(b"\r\n");
        let mut mac = [0u8; 6];
        crate::drivers::nic::draco_nic_read_mac(mac.as_mut_ptr());
        uart_puts(b"[NIC] MAC ");
        for i in 0..6 { uart_put_hex2(mac[i]); if i < 5 { uart_putc(b':'); } }
        uart_puts(b"\r\n");
        set_result(b"NIC: e1000 found, MAC read OK");
    } else if cmd == b"calc" {
        let r = 12345u32.wrapping_mul(6789);
        uart_puts(b"[CALC] 12345 x 6789 = "); uart_put_u32(r); uart_puts(b"\r\n");
        set_result(b"CALC: 12345 x 6789 = 83810205");
    } else if cmd == b"time" {
        let s = bcd2dec(cmos_read(0x00));
        let m = bcd2dec(cmos_read(0x02));
        let h = bcd2dec(cmos_read(0x04));
        uart_puts(b"[RTC] "); uart_put_hex2(h); uart_putc(b':');
        uart_put_hex2(m); uart_putc(b':'); uart_put_hex2(s); uart_puts(b"\r\n");
        set_result(b"RTC: CMOS clock read OK");
    } else if cmd == b"kbd" {
        let mode = crate::drivers::kbd::draco_kbd_cn_mode();
        uart_puts(b"[KBD] 8042 PS/2 ready, CN mode="); uart_put_u32(mode); uart_puts(b"\r\n");
        set_result(b"KBD: PS/2 controller ready");
    } else if cmd == b"mem" {
        let bi = &*((0x7000u64) as *const BootInfo);
        uart_puts(b"[MEM] FB "); uart_put_u32(bi.fb_width); uart_putc(b'x');
        uart_put_u32(bi.fb_height); uart_puts(b" @ "); uart_put_hex(bi.fb_base as u32);
        uart_puts(b"\r\n");
        set_result(b"MEM: GOP framebuffer mapped");
    } else if cmd == b"clear" {
        unsafe { fill_rect(0, 0, FW as i32, FH as i32, 0x050A12); }
        set_result(b"CLEAR: framebuffer repainted");
    } else if cmd == b"thanks" {
        // 启动时 dracokn_init 已打印过 thanks，THANKS_PRINTED 会拦住这次调用。
        // 这里是用户主动点的「Show AAROS Credits」，需要再打一遍。
        crate::dracokn_thanks_force();
        set_result(b"THANKS: AAROS credits printed");
    } else if cmd == b"help" {
        uart_puts(b"[HELP] version/nic/calc/time/kbd/mem/clear/thanks/halt\r\n");
        set_result(b"HELP: 9 kernel commands available");
    } else if cmd == b"halt" {
        uart_puts(b"[HALT] CPU entering cli;hlt\r\n");
        set_result(b"HALT: core halted");
        draw_panel();
        loop { core::arch::asm!("cli; hlt"); }
    } else {
        uart_puts(b"[ERR] unknown command\r\n");
        set_result(b"ERR: unknown command");
    }
}

// ---------------- 渲染: 桌面 (KIOSK 风格, 内核内) ----------------
const C_BG: u32 = 0x050A12;
const C_BAR: u32 = 0x0A1726;
const C_CYAN: u32 = 0x54E3FF;
const C_INK: u32 = 0xC8E8F4;
const C_HL: u32 = 0x39D3A0;
const C_AMBER: u32 = 0xFFC861;
const C_DIM: u32 = 0x5D8199;

static mut SEED: u32 = 1;

fn rnd() -> u32 {
    unsafe { SEED = SEED.wrapping_mul(1664525).wrapping_add(1013904223); SEED }
}

/// 竖直渐变
unsafe fn vgrad(x: i32, y: i32, w: i32, h: i32, top: u32, bot: u32) {
    if h <= 1 { fill_rect(x, y, w, h, top); return; }
    for j in 0..h {
        let t = ((j * 255) / (h - 1)) as u32;
        let r = ((top >> 16 & 0xFF) * (255 - t) + (bot >> 16 & 0xFF) * t) / 255;
        let g = ((top >> 8 & 0xFF) * (255 - t) + (bot >> 8 & 0xFF) * t) / 255;
        let b = ((top & 0xFF) * (255 - t) + (bot & 0xFF) * t) / 255;
        fill_rect(x, y + j, w, 1, (r << 16) | (g << 8) | b);
    }
}

fn isqrt_(v: i32) -> i32 { let mut r = 0i32; while (r + 1) * (r + 1) <= v { r += 1; } r }

/// 圆角矩形
unsafe fn round_rect(x: i32, y: i32, w: i32, h: i32, r: i32, rgb: u32) {
    if r <= 0 { fill_rect(x, y, w, h, rgb); return; }
    if r * 2 >= w || r * 2 >= h { fill_rect(x, y, w, h, rgb); return; }
    fill_rect(x + r, y, w - 2 * r, h, rgb);
    fill_rect(x, y + r, w, h - 2 * r, rgb);
    for j in 0..r {
        let dy = r - j;
        let cut = r - isqrt_(r * r - dy * dy);
        fill_rect(x + cut, y + j, w - 2 * cut, 1, rgb);
        fill_rect(x + cut, y + h - 1 - j, w - 2 * cut, 1, rgb);
    }
}

/// 1px 圆角边框 (先画整块再挖空中间)
unsafe fn round_frame(x: i32, y: i32, w: i32, h: i32, r: i32, rgb: u32, inside: u32) {
    round_rect(x, y, w, h, r, rgb);
    round_rect(x + 1, y + 1, w - 2, h - 2, if r > 1 { r - 1 } else { 0 }, inside);
}

/// 发光 (外扩低亮度)
unsafe fn glow_rect(x: i32, y: i32, w: i32, h: i32, r: i32, rgb: u32, spread: i32) {
    let dim = ((rgb >> 16 & 0xFF) >> 3) << 16 | ((rgb >> 8 & 0xFF) >> 3) << 8 | (rgb & 0xFF) >> 3;
    let mut k = spread;
    while k >= 1 {
        round_rect(x - k, y - k, w + 2 * k, h + 2 * k, r + k, dim);
        k -= 1;
    }
}

unsafe fn dot(cx: i32, cy: i32, r: i32, rgb: u32) {
    let mut j = -r;
    while j <= r {
        let mut i = -r;
        while i <= r {
            if i * i + j * j <= r * r { put_px(cx + i, cy + j, rgb); }
            i += 1;
        }
        j += 1;
    }
}

unsafe fn draw_stars() {
    SEED = 0x515A70C7;
    let n = core::cmp::min(((FW * FH) / 9000) as i32, 300);
    for _ in 0..n {
        let x = (rnd() % (FW + 1)) as i32;
        let y = (rnd() % (FH + 1)) as i32;
        let v = rnd();
        let bright = (v & 0x3F) as u32 + 60;
        let bb = if bright + 40 > 255 { 255 } else { bright + 40 };
        put_px(x, y, (bright << 16) | (bright << 8) | bb);
    }
}

// Draco 星座 (与 LOGO 同一组归一化坐标, 百分数)
static DRACO: [[i32; 2]; 9] = [[12,50],[22,41],[31,29],[43,35],[46,46],[37,51],[52,50],[56,43],[53,33]];

unsafe fn draw_draco() {
    let w = FW as i32; let h = FH as i32;
    for k in 0..8 {
        let x0 = w * DRACO[k][0] / 100; let y0 = h * DRACO[k][1] / 100;
        let x1 = w * DRACO[k + 1][0] / 100; let y1 = h * DRACO[k + 1][1] / 100;
        let dx = (x1 - x0).abs(); let dy = (y1 - y0).abs();
        let steps = if dx > dy { dx } else { dy };
        for t in 0..=steps {
            let x = x0 + (x1 - x0) * t / if steps > 0 { steps } else { 1 };
            let y = y0 + (y1 - y0) * t / if steps > 0 { steps } else { 1 };
            put_px(x, y, 0x1D5568);
        }
    }
    for k in 0..9 {
        let x = w * DRACO[k][0] / 100; let y = h * DRACO[k][1] / 100;
        dot(x, y, 3, 0x2A7E9A);
        dot(x, y, 1, 0x9FF2FF);
    }
}

/// 时钟: 从 CMOS RTC 读 HH:MM
unsafe fn rtc_hhmm() -> [u8; 5] {
    let s = bcd2dec(cmos_read(0x04));
    let m = bcd2dec(cmos_read(0x02));
    let mut out = [b'0', b'0', b':', b'0', b'0'];
    out[0] = b'0' + (s / 10) % 10;
    out[1] = b'0' + s % 10;
    out[3] = b'0' + (m / 10) % 10;
    out[4] = b'0' + m % 10;
    out
}

/// 画一张卡片 (圆角 + 边框 + 左上绿点 + 标题)
unsafe fn card(x: i32, y: i32, w: i32, h: i32, title: &[u8]) -> i32 {
    round_rect(x, y, w, h, 10, 0x081322);
    round_frame(x, y, w, h, 10, 0x1A3246, 0x081322);
    dot(x + 18, y + 22, 4, C_HL);
    draw_text(title, x + 30, y + 12, C_DIM, 1);
    y + 40
}

/// 桌面: 背景 + 顶栏 + 窗口(控件列表) + 右侧卡片 + 底部 Dock
unsafe fn draw_panel() {
    if FB == 0 { return; }
    let w = FW as i32; let h = FH as i32;
    let cw = font::CJK_GW; // 16

    // ---- 0. 背景 ----
    vgrad(0, 0, w, h, 0x061018, 0x02050A);
    draw_stars();
    draw_draco();

    // ---- 1. 顶部面板 ----
    let bar = 48;
    vgrad(0, 0, w, bar, 0x0E1F31, 0x081523);
    fill_rect(0, bar, w, 1, 0x1D3D55);
    dot(28, 24, 3, 0x54E3FF); dot(24, 31, 2, 0x7FF3FF);
    dot(33, 32, 2, 0x54E3FF); dot(29, 38, 2, 0x3FB4D8);

    let mut tx = draw_text(b"AAROS", 48, 16, 0x7FF3FF, 1);
    draw_text("DracoKN 内核 v0.1".as_bytes(), tx + 14, 16, C_DIM, 1);

    // 菜单: 终端(active) / 内核 / 包 / 星座
    let mut mx = 320;
    round_rect(mx - 8, 8, 2 * cw + 16, 32, 8, 0x54E3FF);
    draw_text("终端".as_bytes(), mx, 16, 0x04121C, 1);
    mx += 2 * cw + 16;
    draw_text("内核".as_bytes(), mx + 8, 16, C_DIM, 1);
    mx += 2 * cw + 8;
    draw_text("包".as_bytes(), mx + 8, 16, C_DIM, 1);
    mx += cw + 8;
    draw_text("星座".as_bytes(), mx + 8, 16, C_DIM, 1);

    // 右侧: 架构 pill + 身份 pill + 时钟
    if w >= 1000 {
        let mut rx = w - 16;
        let clk = rtc_hhmm();
        draw_text(&clk, rx - text_w(&clk), 16, 0x54E3FF, 1);
        rx -= text_w(&clk) + 12;
        let pw = text_w(b"user") + 16;
        round_rect(rx - pw, 8, pw, 32, 16, 0x1A1628);
        round_frame(rx - pw, 8, pw, 32, 16, 0x6C4BB0, 0x1A1628);
        draw_text(b"user", rx - pw + 8, 16, 0xB597FC, 1);
        rx -= pw + 10;
        let arch = b"i386 / x86_64 UEFI";
        let aw = text_w(arch) + 16;
        round_rect(rx - aw, 8, aw, 32, 16, 0x0A2232);
        round_frame(rx - aw, 8, aw, 32, 16, 0x1E4763, 0x0A2232);
        draw_text(arch, rx - aw + 8, 16, 0x9FDCFF, 1);
    }

    // ---- 2. 主窗口 (控件列表) ----
    let sidew = 300;
    let mx0 = 24; let my0 = bar + 16;
    let mw = w - mx0 - 24 - sidew - 16;
    let mh = h - my0 - 44;
    let mr = 12;

    glow_rect(mx0, my0, mw, mh, mr, 0x54E3FF, 3);
    round_rect(mx0, my0, mw, mh, mr, 0x0A1420);
    round_frame(mx0, my0, mw, mh, mr, 0x1D3D55, 0x0A1420);

    // 标题栏
    let th = 40;
    vgrad(mx0 + 1, my0 + 1, mw - 2, th - 1, 0x122437, 0x0A1725);
    fill_rect(mx0 + 1, my0 + th, mw - 2, 1, 0x1D3D55);
    dot(mx0 + 24, my0 + 20, 6, 0xFF5F7A);
    dot(mx0 + 46, my0 + 20, 6, 0xFFC861);
    dot(mx0 + 68, my0 + 20, 6, 0x39D3A0);
    draw_text("draco-star — user@AAROS: /".as_bytes(), mx0 + 94, my0 + 12, 0xBFE6F5, 1);

    let bg = "Ada × 汇编 × Rust".as_bytes();
    let bgw = text_w(bg) + 20;
    round_rect(mx0 + mw - bgw - 10, my0 + 7, bgw, 26, 13, 0x1A1628);
    round_frame(mx0 + mw - bgw - 10, my0 + 7, bgw, 26, 13, 0x6C4BB0, 0x1A1628);
    draw_text(bg, mx0 + mw - bgw, my0 + 12, 0xC6A8FF, 1);

    // 正文: HTML 解析出的控件 (data-label + data-cmd)
    let mut ty = my0 + th + 14;
    let tx0 = mx0 + 24;
    let row = 24;
    let tmax = my0 + mh - 34;
    let n = NCTRL;
    if n == 0 {
        draw_text("AAROS 桌面（没找到 aaros-control.html 控件）".as_bytes(), tx0, ty, C_AMBER, 1);
        ty += row;
        draw_text("Ada × 汇编 × Rust  ·  DracoKN 内核".as_bytes(), tx0, ty, 0xA97BFF, 1);
    } else {
        for i in 0..n {
            if ty >= tmax { break; }
            let c = &CTRLS[i];
            let sel = i == SELECTED;
            let col = if sel { C_HL } else { C_INK };
            if sel {
                round_rect(mx0 + 10, ty - 3, mw - 20, row - 2, 6, 0x0E2233);
            }
            // 编号
            let digit = if i < 9 { b'1' + i as u8 } else { b'0' };
            draw_text(&[digit], tx0, ty, col, 1);
            draw_text(b".", tx0 + 8, ty, col, 1);
            // label (HTML 的 data-label), 没有就用 cmd
            let lab = &c.label[..c.label_len];
            draw_text(lab, tx0 + 2 * 8 + 6, ty, col, 1);
            // cmd 小字尾注
            let cl = &c.cmd[..c.cmd_len];
            draw_text(cl, tx0 + 2 * 8 + 6 + text_w(lab) + 16, ty, C_DIM, 1);
            ty += row;
        }
    }

    // 窗口底栏
    let fy = my0 + mh - 30;
    fill_rect(mx0 + 1, fy, mw - 2, 1, 0x1D3D55);
    draw_text("就绪".as_bytes(), mx0 + 16, fy + 7, C_HL, 1);
    draw_text("W/S 选择 · 数字直达 · ENTER 执行".as_bytes(), mx0 + 16 + 2 * cw + 10, fy + 7, C_DIM, 1);

    // ---- 3. 右侧栏 ----
    let sxr = mx0 + mw + 16;
    let sw = if sxr + sidew > w - 8 { w - 8 - sxr } else { sidew };
    if sw > 120 {
        let mut syy = my0;
        let pad = 14;

        // 卡片 1: 系统
        let ch1 = 152;
        card(sxr, syy, sw, ch1, "系统".as_bytes());
        let kv: [(&[u8], &[u8]); 4] = [
            ("发行版".as_bytes(), b"AAROS"),
            ("内核".as_bytes(), b"DracoKN v0.1"),
            ("架构".as_bytes(), b"i386 / x86_64"),
            ("包管理".as_bytes(), b"Draco Star"),
        ];
        for i in 0..4 {
            draw_text(kv[i].0, sxr + pad, syy + 42 + i as i32 * 26, C_DIM, 1);
            draw_text(kv[i].1, sxr + pad + 3 * cw + 8, syy + 42 + i as i32 * 26, C_INK, 1);
        }
        syy += ch1 + 10;

        // 卡片 2: 快捷 (对应 HTML 的控件命令)
        let ch2 = 132;
        card(sxr, syy, sw, ch2, "快捷".as_bytes());
        let qb: [&[u8]; 6] = [b"version", b"nic", b"calc", b"time", b"mem", b"help"];
        let mut bx = sxr + pad; let mut by = syy + 40;
        for i in 0..6 {
            let bw = text_w(qb[i]) + 14;
            if bx + bw > sxr + sw - 10 { bx = sxr + pad; by += 30; }
            round_rect(bx, by, bw, 24, 7, 0x0E2233);
            round_frame(bx, by, bw, 24, 7, 0x1E4763, 0x0E2233);
            draw_text(qb[i], bx + 7, by + 2, 0x9FDCFF, 1);
            bx += bw + 6;
        }
        syy += ch2 + 10;

        // 卡片 3: 状态 (CPU/MEM/UART 条)
        let ch3 = h - 44 - syy;
        if ch3 > 80 {
            card(sxr, syy, sw, ch3, "状态".as_bytes());
            let nm: [&[u8]; 3] = [b"CPU", b"MEM", b"UART"];
            let pct: [i32; 3] = [18, 34, 6];
            for i in 0..3 {
                let yy = syy + 46 + i as i32 * 24;
                draw_text(nm[i], sxr + pad, yy, C_DIM, 1);
                let bx2 = sxr + pad + text_w(nm[i]) + 8;
                let bw2 = sxr + sw - 12 - bx2;
                round_rect(bx2, yy + 5, bw2, 8, 4, 0x12283A);
                let mut fillw = bw2 * pct[i] / 100;
                if fillw < 4 { fillw = 4; }
                round_rect(bx2, yy + 5, fillw, 8, 4, C_HL);
            }
            draw_text(b"Draco Star 2.0.0", sxr + pad, syy + ch3 - 22, 0x2E5468, 1);
        }
    }

    // ---- 4. 底部 Dock / 状态栏 ----
    let dy = h - 40;
    vgrad(0, dy, w, 40, 0x0A1726, 0x050D18);
    fill_rect(0, dy, w, 1, 0x1D3D55);
    dot(26, dy + 20, 6, 0x54E3FF);
    dot(62, dy + 20, 5, 0x3A6C86);
    dot(96, dy + 20, 5, 0x3A6C86);
    dot(130, dy + 20, 5, 0x3A6C86);

    let ver = "AAROS · DracoKN v0.1 · Draco Star 2.0.0".as_bytes();
    draw_text(ver, w - 16 - text_w(ver), dy + 12, C_DIM, 1);
    // 状态: 最近一条命令结果 (替代 就绪)
    let st: &[u8] = &RESULT[..RESULT_LEN];
    draw_text(st, 160, dy + 12, C_HL, 1);
}

// ---------------- 入口 ----------------
/// 由 boot64.asm 在 Ada 链路之后调用；rdi = boot-info 物理指针。
#[no_mangle]
pub extern "C" fn htmlctl_main(bi_ptr: *const BootInfo) -> ! {
    let bi = unsafe { &*bi_ptr };
    unsafe {
        FB = bi.fb_base;
        FW = bi.fb_width;
        FH = bi.fb_height;
        FPITCH = bi.fb_pitch;
        FPF = bi.fb_pixelformat;

        uart_puts(b"\r\n[HTMLCTL] boot-info magic=");
        uart_put_hex(bi.magic);
        uart_puts(b" FB="); uart_put_hex(bi.fb_base as u32);
        uart_puts(b" "); uart_put_u32(FW); uart_putc(b'x'); uart_put_u32(FH);
        uart_puts(b"\r\n");

        // 初始化串口接收 & PS/2
        outb(0x3F8 + 1, 0x00); // 关中断，轮询
        // 清空串口接收 FIFO 中的残留字节（boot 阶段可能收到杂散数据）
        let mut flush: u32 = 0;
        while inb(0x3F8 + 5) & 1 != 0 && flush < 256 { let _ = inb(0x3F8); flush += 1; }
        crate::drivers::kbd::draco_kbd_init();

        // 解析 HTML 控件
        let n = if bi.html_base != 0 && bi.html_size > 0 {
            let html = core::slice::from_raw_parts(bi.html_base as *const u8, bi.html_size as usize);
            parse_controls(html)
        } else { 0 };
        uart_puts(b"[HTMLCTL] parsed "); uart_put_u32(n as u32);
        uart_puts(b" data-cmd controls from aaros-control.html\r\n");
        for i in 0..n {
            uart_putc(b' '); uart_put_u32(i as u32 + 1); uart_putc(b'.');
            for &b in &CTRLS[i].cmd[..CTRLS[i].cmd_len] { uart_putc(b); }
            uart_puts(b"\r\n");
        }

        set_result(b"READY: select a control and press ENTER");
        draw_panel();

        // 主交互循环
        loop {
            if let Some(key) = poll_input() {
                match key {
                    b'w' => {
                        if SELECTED > 0 { SELECTED -= 1; }
                        draw_panel();
                    }
                    b's' => {
                        if SELECTED + 1 < NCTRL { SELECTED += 1; }
                        draw_panel();
                    }
                    b'\n' => {
                        if NCTRL > 0 {
                            let c = CTRLS[SELECTED];
                            let len = c.cmd_len;
                            run_cmd(&c.cmd[..len]);
                            draw_panel();
                        }
                    }
                    b'1'..=b'9' => {
                        let idx = (key - b'1') as usize;
                        if idx < NCTRL {
                            SELECTED = idx;
                            let c = CTRLS[idx];
                            let len = c.cmd_len;
                            run_cmd(&c.cmd[..len]);
                            draw_panel();
                        }
                    }
                    _ => {}
                }
            }
            core::arch::asm!("pause");
        }
    }
}
