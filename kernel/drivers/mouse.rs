// ============================================================
//  DracoKN - kernel/drivers/mouse.rs
//  PS/2 鼠标驱动 (8042 辅助端口, no_std, i686 兼容, 不使用 SSE)
//
//  功能:
//    * 初始化: 启用辅助端口, 复位鼠标, 打开 Stream 数据上报
//    * 轮询: 解析 3 字节移动包 (flags/dx/dy), 维护光标坐标
//    * 左键单击检测 (上升沿), 供 htmlctl 桌面做点击选择
//
//  说明: 采用轮询方式, 与键盘共用 0x60/0x64。
//        0x64 bit0=键盘数据, bit5=鼠标数据, 据此区分来源, 不会串包。
// ============================================================

#[inline(always)]
unsafe fn inb(port: u16) -> u8 {
    let v: u8;
    core::arch::asm!("in al, dx", out("al") v, in("dx") port, options(nomem, nostack));
    v
}
#[inline(always)]
unsafe fn outb(port: u16, val: u8) {
    core::arch::asm!("out dx, al", in("dx") port, in("al") val, options(nomem, nostack));
}

const DATA: u16 = 0x60;
const STAT: u16 = 0x64;
const CMD: u16 = 0x64;

static mut MX: i32 = 0;
static mut MY: i32 = 0;
static mut READY: bool = false;
static mut PKIDX: u32 = 0;
static mut PK: [u8; 3] = [0; 3];
static mut LDOWN: bool = false;
static mut CLICK: u32 = 0;

unsafe fn wait_outbuf() -> bool {
    let mut g = 0u32;
    while g < 500000 { if inb(STAT) & 1 != 0 { return true; } g += 1; }
    false
}
unsafe fn wait_inbuf() {
    let mut g = 0u32;
    while inb(STAT) & 2 != 0 && g < 500000 { g += 1; }
}
unsafe fn read_byte() -> u8 {
    if wait_outbuf() { inb(DATA) } else { 0 }
}
unsafe fn write_ctrl(cmd: u8) {
    wait_inbuf();
    outb(CMD, cmd);
}
unsafe fn send_aux(cmd: u8) {
    write_ctrl(0xD4); // 下一个写入 0x60 的字节送给鼠标
    wait_inbuf();
    outb(DATA, cmd);
}

/// 初始化 PS/2 鼠标。返回 1=鼠标应答, 0=未检测到。
/// 注意: 应在 draco_kbd_init() 之后调用 (键盘驱动会暂时禁用辅助端口)。
#[no_mangle]
pub extern "C" fn draco_mouse_init() -> u32 {
    unsafe {
        // 清空输出缓冲中的残留字节
        let mut g = 0;
        while inb(STAT) & 1 != 0 && g < 128 { let _ = inb(DATA); g += 1; }
        // 启用辅助端口 (键盘接口 0xAE 已由 kbd_init 打开)
        write_ctrl(0xA8);
        let _ = read_byte();
        // 复位鼠标: 期望 0xFA 0xAA 0x00
        send_aux(0xFF);
        let a1 = read_byte();
        let _ = read_byte();
        let _ = read_byte();
        // 设置采样率 100 (0xC8) + 2:1 (0x4D)? 保持默认即可, 直接开上报
        send_aux(0xF4);
        let a4 = read_byte();
        let ok = a1 == 0xFA || a4 == 0xFA;
        READY = ok;
        PKIDX = 0;
        CLICK = 0;
        if ok { 1 } else { 0 }
    }
}

/// 轮询鼠标。返回 1=坐标/按键有更新, 0=无事件。
#[no_mangle]
pub extern "C" fn draco_mouse_poll() -> u32 {
    unsafe {
        if !READY { return 0; }
        let mut changed = 0u32;
        let mut guard = 0;
        // 0x64 bit5 = 辅助设备(鼠标)输出缓冲满
        while inb(STAT) & 0x20 != 0 && guard < 32 {
            let b = inb(DATA);
            PK[PKIDX as usize] = b;
            PKIDX += 1;
            guard += 1;
            if PKIDX >= 3 {
                PKIDX = 0;
                let flags = PK[0];
                let dx = PK[1] as i8 as i32;
                let dy = PK[2] as i8 as i32;
                if flags & 0xC0 != 0 { continue; } // X/Y 溢出, 丢弃本包
                MX += dx;
                MY -= dy; // 屏幕 Y 向下, 鼠标上移为正
                if MX < 0 { MX = 0; }
                if MY < 0 { MY = 0; }
                let left = flags & 1 != 0;
                if left && !LDOWN { CLICK = 1; } // 左键按下沿
                LDOWN = left;
                changed = 1;
            }
        }
        changed
    }
}

#[no_mangle] pub extern "C" fn draco_mouse_x() -> i32 { unsafe { MX } }
#[no_mangle] pub extern "C" fn draco_mouse_y() -> i32 { unsafe { MY } }
#[no_mangle] pub extern "C" fn draco_mouse_set_pos(x: i32, y: i32) { unsafe { MX = x; MY = y; } }
#[no_mangle] pub extern "C" fn draco_mouse_click() -> u32 {
    unsafe { let c = CLICK; CLICK = 0; c }
}
#[no_mangle] pub extern "C" fn draco_mouse_ready() -> u32 {
    unsafe { if READY { 1 } else { 0 } }
}
