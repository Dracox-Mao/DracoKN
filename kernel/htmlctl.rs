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
    for j in 0..h {
        for i in 0..w { put_px(x + i, y + j, rgb); }
    }
}

// ---------------- 8x8 ASCII 字模 (0x20..0x7E) ----------------
static FONT8: [[u8; 8]; 95] = [
    [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00], // ' '
    [0x18,0x3C,0x3C,0x18,0x18,0x00,0x18,0x00], // !
    [0x66,0x66,0x00,0x00,0x00,0x00,0x00,0x00], // "
    [0x66,0xFF,0x66,0x66,0xFF,0x66,0x00,0x00], // #
    [0x18,0x3E,0x60,0x3C,0x06,0x7C,0x18,0x00], // $
    [0x62,0x64,0x08,0x10,0x26,0x46,0x00,0x00], // %
    [0x3C,0x66,0x3C,0x38,0x67,0x66,0x3F,0x00], // &
    [0x18,0x18,0x30,0x00,0x00,0x00,0x00,0x00], // '
    [0x0C,0x18,0x30,0x30,0x30,0x18,0x0C,0x00], // (
    [0x30,0x18,0x0C,0x0C,0x0C,0x18,0x30,0x00], // )
    [0x00,0x66,0x3C,0xFF,0x3C,0x66,0x00,0x00], // *
    [0x00,0x18,0x18,0x7E,0x18,0x18,0x00,0x00], // +
    [0x00,0x00,0x00,0x00,0x00,0x18,0x18,0x30], // ,
    [0x00,0x00,0x00,0x7E,0x00,0x00,0x00,0x00], // -
    [0x00,0x00,0x00,0x00,0x00,0x18,0x18,0x00], // .
    [0x02,0x04,0x08,0x10,0x20,0x40,0x80,0x00], // /
    [0x3C,0x66,0x6E,0x76,0x66,0x66,0x3C,0x00], // 0
    [0x18,0x38,0x18,0x18,0x18,0x18,0x7E,0x00], // 1
    [0x3C,0x66,0x06,0x1C,0x30,0x60,0x7E,0x00], // 2
    [0x3C,0x66,0x06,0x1C,0x06,0x66,0x3C,0x00], // 3
    [0x0C,0x1C,0x3C,0x6C,0x7E,0x0C,0x0C,0x00], // 4
    [0x7E,0x60,0x7C,0x06,0x06,0x66,0x3C,0x00], // 5
    [0x3C,0x60,0x7C,0x66,0x66,0x66,0x3C,0x00], // 6
    [0x7E,0x66,0x0C,0x18,0x18,0x18,0x18,0x00], // 7
    [0x3C,0x66,0x66,0x3C,0x66,0x66,0x3C,0x00], // 8
    [0x3C,0x66,0x66,0x3E,0x06,0x0C,0x38,0x00], // 9
    [0x00,0x18,0x18,0x00,0x18,0x18,0x00,0x00], // :
    [0x00,0x18,0x18,0x00,0x18,0x18,0x30,0x00], // ;
    [0x0C,0x18,0x30,0x60,0x30,0x18,0x0C,0x00], // <
    [0x00,0x00,0x7E,0x00,0x7E,0x00,0x00,0x00], // =
    [0x30,0x18,0x0C,0x06,0x0C,0x18,0x30,0x00], // >
    [0x3C,0x66,0x06,0x0C,0x18,0x00,0x18,0x00], // ?
    [0x3C,0x66,0x6E,0x6E,0x60,0x66,0x3C,0x00], // @
    [0x18,0x3C,0x66,0x66,0x7E,0x66,0x66,0x00], // A
    [0x7C,0x66,0x66,0x7C,0x66,0x66,0x7C,0x00], // B
    [0x3C,0x66,0x60,0x60,0x60,0x66,0x3C,0x00], // C
    [0x78,0x6C,0x66,0x66,0x66,0x6C,0x78,0x00], // D
    [0x7E,0x60,0x60,0x7C,0x60,0x60,0x7E,0x00], // E
    [0x7E,0x60,0x60,0x7C,0x60,0x60,0x60,0x00], // F
    [0x3C,0x66,0x60,0x6E,0x66,0x66,0x3E,0x00], // G
    [0x66,0x66,0x66,0x7E,0x66,0x66,0x66,0x00], // H
    [0x3C,0x18,0x18,0x18,0x18,0x18,0x3C,0x00], // I
    [0x0E,0x06,0x06,0x06,0x06,0x66,0x3C,0x00], // J
    [0x66,0x6C,0x78,0x70,0x78,0x6C,0x66,0x00], // K
    [0x60,0x60,0x60,0x60,0x60,0x60,0x7E,0x00], // L
    [0x63,0x77,0x7F,0x6B,0x63,0x63,0x63,0x00], // M
    [0x66,0x76,0x7E,0x7E,0x6E,0x66,0x66,0x00], // N
    [0x3C,0x66,0x66,0x66,0x66,0x66,0x3C,0x00], // O
    [0x7C,0x66,0x66,0x7C,0x60,0x60,0x60,0x00], // P
    [0x3C,0x66,0x66,0x66,0x6E,0x66,0x3E,0x00], // Q
    [0x7C,0x66,0x66,0x7C,0x6C,0x66,0x66,0x00], // R
    [0x3C,0x66,0x60,0x3C,0x06,0x66,0x3C,0x00], // S
    [0x7E,0x18,0x18,0x18,0x18,0x18,0x18,0x00], // T
    [0x66,0x66,0x66,0x66,0x66,0x66,0x3C,0x00], // U
    [0x66,0x66,0x66,0x66,0x66,0x3C,0x18,0x00], // V
    [0x63,0x63,0x63,0x6B,0x7F,0x77,0x63,0x00], // W
    [0x66,0x66,0x3C,0x18,0x3C,0x66,0x66,0x00], // X
    [0x66,0x66,0x66,0x3C,0x18,0x18,0x18,0x00], // Y
    [0x7E,0x06,0x0C,0x18,0x30,0x60,0x7E,0x00], // Z
    [0x3C,0x30,0x30,0x30,0x30,0x30,0x3C,0x00], // [
    [0x80,0x40,0x20,0x10,0x08,0x04,0x02,0x00], // '\'
    [0x3C,0x0C,0x0C,0x0C,0x0C,0x0C,0x3C,0x00], // ]
    [0x18,0x3C,0x66,0x00,0x00,0x00,0x00,0x00], // ^
    [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0xFF], // _
    [0x30,0x18,0x0C,0x00,0x00,0x00,0x00,0x00], // `
    [0x00,0x00,0x3C,0x06,0x3E,0x66,0x3E,0x00], // a
    [0x60,0x60,0x7C,0x66,0x66,0x66,0x7C,0x00], // b
    [0x00,0x00,0x3C,0x60,0x60,0x60,0x3C,0x00], // c
    [0x06,0x06,0x3E,0x66,0x66,0x66,0x3E,0x00], // d
    [0x00,0x00,0x3C,0x66,0x7E,0x60,0x3C,0x00], // e
    [0x1C,0x30,0x7C,0x30,0x30,0x30,0x30,0x00], // f
    [0x00,0x00,0x3E,0x66,0x66,0x3E,0x06,0x3C], // g
    [0x60,0x60,0x7C,0x66,0x66,0x66,0x66,0x00], // h
    [0x18,0x00,0x18,0x18,0x18,0x18,0x18,0x00], // i
    [0x0C,0x00,0x0C,0x0C,0x0C,0x0C,0x0C,0x78], // j
    [0x60,0x60,0x66,0x6C,0x78,0x6C,0x66,0x00], // k
    [0x38,0x18,0x18,0x18,0x18,0x18,0x3C,0x00], // l
    [0x00,0x00,0x66,0x7F,0x7F,0x6B,0x63,0x00], // m
    [0x00,0x00,0x7C,0x66,0x66,0x66,0x66,0x00], // n
    [0x00,0x00,0x3C,0x66,0x66,0x66,0x3C,0x00], // o
    [0x00,0x00,0x7C,0x66,0x66,0x7C,0x60,0x60], // p
    [0x00,0x00,0x3E,0x66,0x66,0x3E,0x06,0x06], // q
    [0x00,0x00,0x7C,0x66,0x60,0x60,0x60,0x00], // r
    [0x00,0x00,0x3E,0x60,0x3C,0x06,0x7C,0x00], // s
    [0x30,0x30,0x7C,0x30,0x30,0x30,0x1C,0x00], // t
    [0x00,0x00,0x66,0x66,0x66,0x66,0x3E,0x00], // u
    [0x00,0x00,0x66,0x66,0x66,0x3C,0x18,0x00], // v
    [0x00,0x00,0x63,0x6B,0x7F,0x7F,0x36,0x00], // w
    [0x00,0x00,0x66,0x3C,0x18,0x3C,0x66,0x00], // x
    [0x00,0x00,0x66,0x66,0x66,0x3E,0x06,0x3C], // y
    [0x00,0x00,0x7E,0x0C,0x18,0x30,0x7E,0x00], // z
    [0x0E,0x18,0x18,0x70,0x18,0x18,0x0E,0x00], // {
    [0x18,0x18,0x18,0x18,0x18,0x18,0x18,0x00], // |
    [0x70,0x18,0x18,0x0E,0x18,0x18,0x70,0x00], // }
    [0x76,0xDC,0x00,0x00,0x00,0x00,0x00,0x00], // ~
];

unsafe fn put_ascii(c: u8, x: i32, y: i32, rgb: u32, s: i32) {
    if c < 0x20 || c > 0x7E { return; }
    let g = &FONT8[(c - 0x20) as usize];
    for r in 0i32..8 {
        let bits = g[r as usize];
        for col in 0i32..8 {
            if bits & (0x80u8 >> col) != 0 {
                fill_rect(x + col * s, y + r * s, s, s, rgb);
            }
        }
    }
}

unsafe fn draw_text(bytes: &[u8], x: i32, y: i32, rgb: u32, scale: i32) -> i32 {
    let mut cx = x;
    for &c in bytes {
        if cx >= FW as i32 - 8 * scale { break; }
        put_ascii(c, cx, y, rgb, scale);
        cx += 8 * scale;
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

// ---------------- 渲染控制面板 ----------------
const C_BG: u32 = 0x050A12;
const C_BAR: u32 = 0x0A1726;
const C_CYAN: u32 = 0x54E3FF;
const C_INK: u32 = 0xC8E8F4;
const C_HL: u32 = 0x39D3A0;
const C_AMBER: u32 = 0xFFC861;

unsafe fn draw_panel() {
    if FB == 0 { return; }
    fill_rect(0, 0, FW as i32, FH as i32, C_BG);
    // 顶部标题条
    fill_rect(0, 0, FW as i32, 40, C_BAR);
    draw_text(b"AAROS CONTROL SURFACE  -  HTML -> KERNEL COMMAND BUS", 24, 12, C_CYAN, 2);
    fill_rect(0, 40, FW as i32, 2, 0x1D3D55);

    // 控件列表
    let n = NCTRL;
    let mut y = 60i32;
    for i in 0..n {
        let c = &CTRLS[i];
        let color = if i == SELECTED { C_HL } else { C_INK };
        // scale=2 时每个字符宽 16px，所有偏移都按 16 的倍数排布，避免重叠
        let marker: &[u8] = if i == SELECTED { b">" } else { b" " };
        draw_text(marker, 24, y, color, 2);       // x=24
        draw_text(b"[", 24 + 16, y, color, 2);    // x=40
        let digit = if i < 9 { b'1' + i as u8 } else { b'0' }; // 1..9，第10项显示0
        draw_text(&[digit], 24 + 32, y, color, 2); // x=56
        draw_text(b"]", 24 + 48, y, color, 2);    // x=72
        draw_text(&c.label[..c.label_len], 24 + 80, y, color, 2); // x=104
        y += 22;
    }

    // 状态栏
    let sy = FH as i32 - 48;
    fill_rect(0, sy, FW as i32, 48, C_BAR);
    draw_text(b"STATUS:", 16, sy + 8, C_CYAN, 1);
    draw_text(&RESULT[..RESULT_LEN], 16 + 56, sy + 8, C_AMBER, 1);
    draw_text(b"W/S select  |  number jump  |  ENTER run  (serial or PS/2)", 16, sy + 26, C_HL, 1);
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
