// ============================================================
//  DracoKN - kernel/dracokn.rs
//  Rust 组件: 运行时核心 (i686 裸机, no_std)
//    * VGA 文本控制台 (80x25, 16 色)
//    * 16550 UART 串口(COM1)
//    * 第一个入口 dracokn_init(magic, mbi)
//    * 向下供 Ada 回调: dracokn_rust_alive()
// ============================================================

#![no_std]
#![no_main]

use core::panic::PanicInfo;

#[path = "drivers/mod.rs"]
mod drivers;

// HTML 控制面板 / 内核命令总线 (由 boot64.asm 在 Ada 链路后调用)
#[path = "htmlctl.rs"]
mod htmlctl;

// ---------------- x86 端口 I/O ----------------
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

// ---------------- VGA ----------------
const VGA: *mut u16 = 0xB8000 as *mut u16;
const W: usize = 80;
const H: usize = 25;

pub const WHITE: u8 = 0x0F;
pub const CYAN: u8 = 0x0B;
pub const GREEN: u8 = 0x0A;
pub const YELLOW: u8 = 0x0E;
pub const MAGENTA: u8 = 0x0D;

static mut ROW: usize = 0;
static mut COL: usize = 0;

fn vga_clear() {
    let mut i = 0;
    while i < W * H {
        unsafe { core::ptr::write_volatile(VGA.add(i), 0x0F20) };
        i += 1;
    }
    unsafe {
        ROW = 0;
        COL = 0;
    }
}

fn vga_scroll() {
    unsafe {
        if ROW >= H {
            let mut r = 1;
            while r < H {
                let mut c = 0;
                while c < W {
                    let v = core::ptr::read_volatile(VGA.add(r * W + c));
                    core::ptr::write_volatile(VGA.add((r - 1) * W + c), v);
                    c += 1;
                }
                r += 1;
            }
            let mut c = 0;
            while c < W {
                core::ptr::write_volatile(VGA.add((H - 1) * W + c), 0x0F20);
                c += 1;
            }
            ROW = H - 1;
        }
    }
}

fn emit(b: u8, color: u8) {
    unsafe {
        while inb(0x3F8 + 5) & 0x20 == 0 {}
        outb(0x3F8, b);
        outb(0xE9, b);
    }
    unsafe {
        if b == b'\n' {
            COL = 0;
            ROW += 1;
        } else {
            core::ptr::write_volatile(VGA.add(ROW * W + COL), ((color as u16) << 8) | b as u16);
            COL += 1;
            if COL >= W {
                COL = 0;
                ROW += 1;
            }
        }
        vga_scroll();
    }
}

fn puts(s: &str, color: u8) {
    for &b in s.as_bytes() {
        emit(b, color);
    }
}

fn put_u32(mut v: u32, color: u8) {
    if v == 0 {
        emit(b'0', color);
        return;
    }
    let mut buf = [0u8; 10];
    let mut i = 10;
    while v > 0 && i > 0 {
        i -= 1;
        buf[i] = b'0' + (v % 10) as u8;
        v /= 10;
    }
    let mut k = i;
    while k < 10 {
        emit(buf[k], color);
        k += 1;
    }
}

fn put_hex(v: u32, color: u8) {
    const HEX: &[u8; 16] = b"0123456789ABCDEF";
    puts("0x", color);
    let mut sh: i32 = 28;
    loop {
        emit(HEX[((v >> (sh as u32)) & 0xF) as usize], color);
        if sh == 0 {
            break;
        }
        sh -= 4;
    }
}

fn serial_init() {
    unsafe {
        outb(0x3F8 + 1, 0x00);
        outb(0x3F8 + 3, 0x80);
        outb(0x3F8 + 0, 0x03);
        outb(0x3F8 + 1, 0x00);
        outb(0x3F8 + 3, 0x03);
        outb(0x3F8 + 2, 0xC7);
        outb(0x3F8 + 4, 0x0B);
    }
}

// ---------------- Rust 入口 ----------------
#[no_mangle]
pub extern "C" fn dracokn_init(magic: u32, mbi: u32) {
    vga_clear();
    serial_init();

    puts("  +--------------------------------------+\n", CYAN);
    puts("  |  D r a c o K N   K e r n e l  v0.1   |\n", CYAN);
    puts("  |  Ada  x  Rust  x  Assembly           |\n", CYAN);
    puts("  +--------------------------------------+\n", CYAN);
    puts("\n", WHITE);

    puts("[RUST] init OK : serial(COM1 38400) + VGA(80x25)\n", GREEN);
    puts("[RUST] multiboot magic = ", GREEN);
    put_hex(magic, CYAN);
    if cfg!(target_pointer_width = "64") {
        puts("  (expect 0xAA64AA64)\n", GREEN);
    } else {
        puts("  (expect 0x2BADB002)\n", GREEN);
    }
    puts("[RUST] multiboot info  = ", GREEN);
    put_hex(mbi, CYAN);
    puts("\n", GREEN);

    let a: u32 = 12345;
    let b: u32 = 6789;
    puts("[RUST] 12345 x 6789 = ", GREEN);
    put_u32(a.wrapping_mul(b), YELLOW);
    puts("\n", GREEN);

    puts("[RUST] squares 1..8 =", GREEN);
    let mut i = 1u32;
    while i <= 8 {
        puts(" ", GREEN);
        put_u32(i * i, YELLOW);
        i += 1;
    }
    puts("\n", GREEN);

    puts("[RUST] fibonacci: ", GREEN);
    let (mut x, mut y) = (0u32, 1u32);
    let mut k = 0;
    while k < 10 {
        put_u32(x, YELLOW);
        puts(" ", GREEN);
        let t = x.wrapping_add(y);
        x = y;
        y = t;
        k += 1;
    }
    puts("\n", GREEN);

    puts("[RUST] control -> Ada (asm trampoline)\n", MAGENTA);
    puts("----------------------------------------\n", WHITE);

    print_nic_report();
    print_kbd_report();

    // 内核内置鸣谢（放在 Rust 阶段，保证一定能看到）
    dracokn_thanks();
}

// ---------------- 鸣谢 / THANKS ----------------
// 内核内置的 `thanks`，Ada 侧可直接调用 dracokn_thanks() 打印。
static mut THANKS_PRINTED: bool = false;

#[no_mangle]
pub extern "C" fn dracokn_thanks() {
    // 只打印一次: Rust 阶段末尾与 Ada 回调路径都会调用本函数
    unsafe {
        if THANKS_PRINTED { return; }
        THANKS_PRINTED = true;
    }
    dracokn_thanks_body();
}

/// 交互式重打鸣谢 (HTML 控制面的 thanks 命令用): 不看 THANKS_PRINTED
#[no_mangle]
pub extern "C" fn dracokn_thanks_force() {
    dracokn_thanks_body();
}

fn dracokn_thanks_body() {
    puts("\n", WHITE);
    puts("+----------------------------------------------+\n", CYAN);
    puts("|        A A R O S   .   T H A N K S           |\n", CYAN);
    puts("+----------------------------------------------+\n", CYAN);

    puts("[DISTRO] AAROS  =  ", GREEN);
    puts("Ada x Assembly x Rust OS\n", YELLOW);
    puts("         three languages, one small kernel\n", WHITE);

    if cfg!(target_pointer_width = "64") {
        puts("[KERNEL] DracoKN  -  x86-64 Long Mode ELF64\n", GREEN);
    } else {
        puts("[KERNEL] DracoKN  -  i386 Multiboot ELF32\n", GREEN);
    }
    puts("         Rust console + ASM trampoline + Ada logic\n", WHITE);

    puts("[FONT]   Ubuntu Sans Mono Bold 1.100\n", GREEN);
    puts("         (c) 2011,2022,2023 Canonical Ltd.\n", WHITE);
    puts("         Ubuntu Font Licence 1.0\n", WHITE);
    puts("         ubuntu.com/legal/font-licence\n", WHITE);
    puts("         + Noto Sans CJK (SIL OFL 1.1)\n", WHITE);

    puts("[FLOSS]  binutils GCC GNAT rustc clang LLD nasm\n", GREEN);
    puts("         xorriso QEMU weston cage Dillo\n", WHITE);

    puts("[THANKS] Canonical (fonts) + all FLOSS projects\n", GREEN);
    puts("         and Dracox-Mao - who started AAROS,\n", YELLOW);
    puts("         fought the boot process,\n", YELLOW);
    puts("         and pushed it one more step\n", YELLOW);
    puts("         in countless 'try again' nights.\n", YELLOW);

    puts("[LICENSE] DracoKN / AAROS : MITNC-1.0 (MIT + NO CLAUDE)\n", GREEN);
    puts("----------------------------------------------\n", WHITE);
    puts("Open source is good. If it works, it works.\n", WHITE);
    puts("github.com/Dracox-Mao/DracoKN\n", WHITE);
    puts("\n", WHITE);
}

// ---------------- 驱动层: 网卡 + 键盘 ----------------
fn print_nic_report() {
    puts("\n[DRV] net: probe ...\n", CYAN);
    let r = drivers::nic::draco_nic_init();
    if r == 0 {
        puts("[DRV] net: no NIC found (NE2000/e1000/RTL8139)\n", YELLOW);
        return;
    }
    let id = drivers::nic::draco_nic_id();
    let vendor = ((id >> 16) & 0xFFFF) as u16;
    let device = (id & 0xFFFF) as u16;
    puts("[DRV] net: found vendor=", GREEN);
    put_hex(vendor as u32, CYAN);
    puts(" device=", GREEN);
    put_hex(device as u32, CYAN);
    puts("\n", GREEN);
    let mut mac = [0u8; 6];
    drivers::nic::draco_nic_read_mac(mac.as_mut_ptr());
    puts("[DRV] net: MAC ", GREEN);
    let mut i = 0;
    while i < 6 {
        put_hex(mac[i] as u32, YELLOW);
        if i < 5 { puts(":", GREEN); }
        i += 1;
    }
    puts("\n", GREEN);
}

fn print_kbd_report() {
    drivers::kbd::draco_kbd_init();
    puts("[DRV] kbd: 8042 ready (PS/2, Ctrl+Space = 中/英)\n", GREEN);
    puts("[DRV] kbd: 中文布局示例 ni->", GREEN);
    let mut c = [0u8; 4];
    // 模拟: 直接从映射表取 "ni" -> 你 (GBK C4E3)
    c[0] = 0xC4; c[1] = 0xE3;
    emit(c[0], YELLOW);
    emit(c[1], YELLOW);
    puts("  hao->", GREEN);
    emit(0xBA, YELLOW); emit(0xC3, YELLOW);
    puts("\n", GREEN);
}

/// 交互小循环: 读键盘, 把字符打到串口; 用于演示键盘驱动
pub fn keyboard_loop() -> ! {
    let mut buf = [0u8; 8];
    loop {
        let n = drivers::kbd::draco_kbd_poll();
        if n != 0 {
            let l = drivers::kbd::draco_kbd_take(buf.as_mut_ptr()) as usize;
            let mut i = 0;
            while i < l {
                emit(buf[i], YELLOW);
                i += 1;
            }
        }
        unsafe { core::arch::asm!("hlt") }
    }
}

// ---------------- 供 Ada 回调 ----------------
#[no_mangle]
pub extern "C" fn dracokn_rust_alive() -> u32 {
    puts("[RUST] ~ called from Ada: rust still alive ~\n", CYAN);
    // 注意：不在此处调用 dracokn_thanks()，否则会与 dracokn_init() 末尾的调用重复打印
    0xAA55AA55
}

// ---------------- panic ----------------
#[panic_handler]
fn on_panic(_i: &PanicInfo) -> ! {
    puts("\n[PANIC] Rust ran into panic path\n", 0x0C);
    loop {
        unsafe { core::arch::asm!("cli; hlt") }
    }
}
