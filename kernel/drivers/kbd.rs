// ============================================================
//  DracoKN - kernel/drivers/kbd.rs
//  键盘驱动: PS/2 8042 扫描码 + 中英文双语布局
//
//  功能:
//    * 读 0x60 扫描码, 处理 Set 1 (XT) 简单扫码
//    * 支持 Shift / CapsLock / 中文切换 (左Ctrl+空格)
//    * 中文模式: 用 3 字节 GBK 映射表 (常用字) 输出
//    * 提供 draco_kbd_poll() 轮询一个字符
//  说明: 无终端会话管理, 只做"读键 → 转字符"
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

const KBD_DATA: u16 = 0x60;
const KBD_STAT: u16 = 0x64;
const KBD_CMD: u16 = 0x64;

// ---------------- 键盘状态 ----------------
static mut SHIFT: bool = false;
static mut CTRL: bool = false;
static mut CAPS: bool = false;
static mut CN_MODE: bool = false;   // 中文输入模式 (Ctrl+Space 切换)
static mut CN_BUF: [u8; 64] = [0; 64];
static mut CN_LEN: usize = 0;

/// 基础扫描码 → ASCII (Set 1 布局, 不区分大小写)
pub fn scancode_to_ascii(sc: u8, shift: bool, caps: bool) -> Option<u8> {
    let base = match sc {
        0x02 => b'1', 0x03 => b'2', 0x04 => b'3', 0x05 => b'4', 0x06 => b'5',
        0x07 => b'6', 0x08 => b'7', 0x09 => b'8', 0x0A => b'9', 0x0B => b'0',
        0x0C => b'-', 0x0D => b'=', 0x0E => 0x08, // backspace
        0x0F => b'\t',
        0x10 => b'q', 0x11 => b'w', 0x12 => b'e', 0x13 => b'r', 0x14 => b't',
        0x15 => b'y', 0x16 => b'u', 0x17 => b'i', 0x18 => b'o', 0x19 => b'p',
        0x1A => b'[', 0x1B => b']', 0x1C => b'\n',
        0x1E => b'a', 0x1F => b's', 0x20 => b'd', 0x21 => b'f', 0x22 => b'g',
        0x23 => b'h', 0x24 => b'j', 0x25 => b'k', 0x26 => b'l',
        0x27 => b';', 0x28 => b'\'', 0x29 => b'`',
        0x2B => b'\\',
        0x2C => b'z', 0x2D => b'x', 0x2E => b'c', 0x2F => b'v', 0x30 => b'b',
        0x31 => b'n', 0x32 => b'm', 0x33 => b',', 0x34 => b'.', 0x35 => b'/',
        0x39 => b' ',
        _ => return None,
    };
    if base.is_ascii_alphabetic() {
        let up = shift ^ caps;
        return Some(if up { base.to_ascii_uppercase() } else { base });
    }
    if shift {
        match base {
            b'1' => return Some(b'!'), b'2' => return Some(b'@'),
            b'3' => return Some(b'#'), b'4' => return Some(b'$'),
            b'5' => return Some(b'%'), b'6' => return Some(b'^'),
            b'7' => return Some(b'&'), b'8' => return Some(b'*'),
            b'9' => return Some(b'('), b'0' => return Some(b')'),
            b'-' => return Some(b'_'), b'=' => return Some(b'+'),
            b'[' => return Some(b'{'), b']' => return Some(b'}'),
            b';' => return Some(b':'), b'\'' => return Some(b'"'),
            b'`' => return Some(b'~'), b'\\' => return Some(b'|'),
            b',' => return Some(b'<'), b'.' => return Some(b'>'),
            b'/' => return Some(b'?'),
            _ => {}
        }
    }
    Some(base)
}

// ---------------- 中文布局 (常用字 GBK 编码表) ----------------
/// 极简中文输入映射: 拼音首字母 → GBK 双字节
/// 只覆盖高频 32 字, 示范"中文布局"能力; 可扩表
static CN_TABLE: [(&str, &[u8]); 32] = [
    ("ni", &[0xC4, 0xE3]),   // 你
    ("hao", &[0xBA, 0xC3]),  // 好
    ("shi", &[0xCA, 0xC7]),  // 是
    ("de", &[0xB5, 0xC4]),   // 的
    ("le", &[0xC1, 0xCB]),   // 了
    ("zhong", &[0xD6, 0xD0]),// 中
    ("guo", &[0xB9, 0xFA]),  // 国
    ("ren", &[0xC8, 0xCB]),  // 人
    ("da", &[0xB4, 0xF3]),   // 大
    ("xiao", &[0xD0, 0xA1]), // 小
    ("shang", &[0xC9, 0xCF]),// 上
    ("xia", &[0xCF, 0xC2]),  // 下
    ("wo", &[0xCE, 0xD2]),   // 我
    ("ta", &[0xCB, 0xFB]),   // 他
    ("n", &[0xC4, 0xE3]),    // 你 (简写)
    ("h", &[0xBA, 0xC3]),    // 好 (简写)
    ("a", &[0xB0, 0xA1]),    // 啊
    ("b", &[0xB2, 0xBB]),    // 不
    ("c", &[0xB3, 0xE4]),    // 吃
    ("d", &[0xB4, 0xF3]),    // 大
    ("e", &[0xB6, 0xEE]),    // 二
    ("f", &[0xB7, 0xA2]),    // 发
    ("g", &[0xB8, 0xF6]),    // 个
    ("j", &[0xBD, 0xF7]),    // 进
    ("k", &[0xBF, 0xAA]),    // 开
    ("l", &[0xC0, 0xB4]),    // 来
    ("m", &[0xC3, 0xC7]),    // 们
    ("q", &[0xC7, 0xEB]),    // 请
    ("s", &[0xCA, 0xC7]),    // 是
    ("t", &[0xCC, 0xEC]),    // 天
    ("w", &[0xCE, 0xD2]),    // 我
    ("z", &[0xD4, 0xDA]),    // 在
];

/// 查中文表: 把拼音 (小写) 映射成 GBK 双字节, 返回写入 CN_BUF 的长度
fn lookup_cn(pinyin: &[u8]) -> Option<(u8, u8)> {
    let mut s = [0u8; 8];
    let n = if pinyin.len() > 8 { 8 } else { pinyin.len() };
    let mut i = 0;
    while i < n {
        s[i] = pinyin[i];
        i += 1;
    }
    let mut k = 0;
    while k < CN_TABLE.len() {
        let (word, bytes) = CN_TABLE[k];
        if word.as_bytes() == &s[..n] {
            return Some((bytes[0], bytes[1]));
        }
        k += 1;
    }
    None
}

/// 把中文缓冲区里收集到的字母转成 GBK 字符; 返回写入 CN_BUF 的字节数
fn cn_commit() -> usize {
    unsafe {
        let n = CN_LEN;
        if n == 0 { return 0; }
        if let Some((hi, lo)) = lookup_cn(&CN_BUF[..n]) {
            CN_BUF[0] = hi;
            CN_BUF[1] = lo;
            CN_LEN = 2;
            return 2;
        }
        CN_LEN = 0;
        0
    }
}

// ---------------- 键盘轮询 ----------------
/// 读取一个按键事件, 返回 0=无, 1=有 (字符存在 CN_BUF, 长度 CN_LEN)
#[no_mangle]
pub extern "C" fn draco_kbd_poll() -> u32 {
    unsafe {
        // 8042 输出缓冲满?
        let st = inb(KBD_STAT);
        if st & 1 == 0 { return 0; }
        let sc = inb(KBD_DATA);
        // 松键 (最高位 1)
        if sc & 0x80 != 0 {
            let code = sc & 0x7F;
            if code == 0x2A || code == 0x36 { SHIFT = false; }
            if code == 0x1D { CTRL = false; }
            return 0;
        }
        // 修饰键
        if sc == 0x2A || sc == 0x36 { SHIFT = true; return 0; }
        if sc == 0x1D { CTRL = true; return 0; }
        if sc == 0x3A { CAPS = !CAPS; return 0; }
        if sc == 0x39 && CTRL {
            CN_MODE = !CN_MODE;
            CN_LEN = 0;
            return 0;
        }
        // 中文模式: 字母累积拼音, 回车/空格提交
        if CN_MODE {
            if sc == 0x1C || sc == 0x39 {
                let l = cn_commit();
                return if l > 0 { 1 } else { 0 };
            }
            if let Some(c) = scancode_to_ascii(sc, false, false) {
                if c.is_ascii_lowercase() {
                    if CN_LEN < 8 { CN_BUF[CN_LEN] = c; CN_LEN += 1; }
                    return 0;
                }
            }
            return 0;
        }
        // 英文模式: 直接转 ASCII
        if let Some(c) = scancode_to_ascii(sc, SHIFT, CAPS) {
            CN_BUF[0] = c;
            CN_LEN = 1;
            return 1;
        }
    }
    0
}

#[no_mangle]
pub extern "C" fn draco_kbd_cn_mode() -> u32 {
    unsafe { if CN_MODE { 1 } else { 0 } }
}

/// 取当前字符缓冲 (返回长度, 指针通过 out 填)
#[no_mangle]
pub extern "C" fn draco_kbd_take(out: *mut u8) -> u32 {
    unsafe {
        let n = CN_LEN;
        let mut i = 0;
        while i < n {
            *out.add(i) = CN_BUF[i];
            i += 1;
        }
        CN_LEN = 0;
        n as u32
    }
}

/// 初始化 8042: 清输出缓冲, 开键盘
#[no_mangle]
pub extern "C" fn draco_kbd_init() -> u32 {
    unsafe {
        // 清空输出缓冲
        let mut guard = 0;
        while inb(KBD_STAT) & 1 != 0 && guard < 64 {
            let _ = inb(KBD_DATA);
            guard += 1;
        }
        // 使能键盘接口 (命令 0xAE)
        outb(KBD_CMD, 0xAE);
    }
    1
}
