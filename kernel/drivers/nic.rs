// ============================================================
//  DracoKN - kernel/drivers/nic.rs
//  网卡驱动: ISA NE2000 (0x300) 探测 + PCI 扫描 (e1000/RTL8139 厂商)
//
//  设计目标 (裸机最小可用):
//    * 扫描 PCI 总线 0..31 设备, 识别常见网卡厂商 (Intel 0x8086 / Realtek 0x10EC)
//    * 探测 NE2000: 读 ISR/CR 复位序列, 读到 MAC 地址 (PROM 0x00..0x06)
//    * 提供 nic_status() / nic_mac() 给控制台输出
//  没有网络协议栈 — 只做到"驱动认卡、读 MAC、报告状态"
// ============================================================

use core::ptr::read_volatile;
use core::ptr::write_volatile;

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

#[inline(always)]
unsafe fn inw(port: u16) -> u16 {
    let v: u16;
    core::arch::asm!("in ax, dx", out("ax") v, in("dx") port, options(nomem, nostack));
    v
}

#[inline(always)]
unsafe fn outw(port: u16, val: u16) {
    core::arch::asm!("out dx, ax", in("dx") port, in("ax") val, options(nomem, nostack));
}

#[inline(always)]
unsafe fn inl(port: u16) -> u32 {
    let v: u32;
    core::arch::asm!("in eax, dx", out("eax") v, in("dx") port, options(nomem, nostack));
    v
}

#[inline(always)]
unsafe fn outl(port: u16, val: u32) {
    core::arch::asm!("out dx, eax", in("dx") port, in("eax") val, options(nomem, nostack));
}

// ---------------- PCI 配置空间 ----------------
const PCI_ADDR: u16 = 0xCF8;
const PCI_DATA: u16 = 0xCFC;

fn pci_read32(bus: u8, dev: u8, func: u8, off: u8) -> u32 {
    let addr: u32 = 0x8000_0000
        | ((bus as u32) << 16)
        | ((dev as u32) << 11)
        | ((func as u32) << 8)
        | ((off as u32) & 0xFC);
    unsafe {
        outl(PCI_ADDR, addr);
        inl(PCI_DATA)
    }
}

/// PCI 扫描得到的网卡信息
pub struct PciNic {
    pub vendor: u16,
    pub device: u16,
    pub bus: u8,
    pub dev: u8,
    pub kind: &'static str,
    pub bar0: u32,
}

/// 已知网卡厂商 (vendor, device 范围) → 名字
fn pci_nic_name(vendor: u16, device: u16) -> Option<&'static str> {
    match (vendor, device) {
        (0x8086, 0x100E) => Some("Intel 82540EM (e1000)"),
        (0x8086, 0x100F) => Some("Intel 82545EM (e1000)"),
        (0x8086, 0x1004) => Some("Intel 82543GC (e1000)"),
        (0x8086, 0x15A3) => Some("Intel 82574L (e1000e)"),
        (0x10EC, 0x8139) => Some("Realtek RTL8139"),
        (0x10EC, 0x8168) => Some("Realtek RTL8168"),
        (0x10EC, 0x8029) => Some("Realtek RTL8029 (NE2000)"),
        (0x1106, 0x3065) => Some("VIA VT6102 Rhine"),
        (0x1022, 0x2000) => Some("AMD PCnet"),
        (0x1AF4, 0x1000) => Some("VirtIO Net"),
        _ => None,
    }
}

/// 扫描 PCI 总线 0..255, bus 0..8 (QEMU 默认只挂 bus 0)
pub fn pci_scan_nics() -> Option<PciNic> {
    let mut bus = 0u8;
    while bus < 8 {
        let mut dev = 0u8;
        while dev < 32 {
            let id = pci_read32(bus, dev, 0, 0x00);
            let vendor = (id & 0xFFFF) as u16;
            if vendor == 0xFFFF || vendor == 0x0000 {
                dev += 1;
                continue;
            }
            let device = (id >> 16) as u16;
            if let Some(kind) = pci_nic_name(vendor, device) {
                let class = pci_read32(bus, dev, 0, 0x08) >> 24;
                if class == 0x02 {
                    let bar0 = pci_read32(bus, dev, 0, 0x10) & 0xFFFF_FFF0;
                    return Some(PciNic { vendor, device, bus, dev, kind, bar0 });
                }
            }
            dev += 1;
        }
        bus += 1;
    }
    None
}

// ---------------- NE2000 (ISA, 0x300) ----------------
const NE_BASE: u16 = 0x300;
const NE_TCR: u16 = 0x0;   // transmit config (write)
const NE_CR:  u16 = 0x0;   // command register
const NE_ISR: u16 = 0x7;   // interrupt status
const NE_PROM: u16 = 0x1;  // data port (remote DMA)
const NE_RBCR0: u16 = 0x1;
const NE_RBCR1: u16 = 0x2;
const NE_RSAR0: u16 = 0x8;
const NE_RSAR1: u16 = 0x9;

/// 读 NE2000 的 16 字节 PROM (前 6 字节为 MAC)
fn ne2000_read_prom() -> [u8; 6] {
    let mut mac = [0u8; 6];
    unsafe {
        // 复位
        outb(NE_BASE + NE_CR, 0x21);
        // 读 PROM: CR = RD0 | STA | DMP? 用 remote read 更简单:
        // 先设 remote DMA 从地址 0 读 16 字节 (PROM 在 remote DMA 地址 0)
        outb(NE_BASE + NE_CR, 0x21);           // stop
        outb(NE_BASE + NE_RBCR0, 16);
        outb(NE_BASE + NE_RBCR1, 0);
        outb(NE_BASE + NE_RSAR0, 0);
        outb(NE_BASE + NE_RSAR1, 0);
        outb(NE_BASE + NE_CR, 0x0A);           // remote read + start
        let mut i = 0;
        while i < 16 {
            let b = inb(NE_BASE + NE_PROM);
            if i < 6 {
                mac[i] = b;
            }
            i += 1;
        }
        // 让 ISR 不过期: 读一下
        let _ = inb(NE_BASE + NE_ISR);
    }
    mac
}

/// NE2000 探测: 复位后看 ISR 复位位 (0x80)
fn ne2000_probe() -> bool {
    unsafe {
        outb(NE_BASE + NE_CR, 0x21); // stop + reset
        let _ = inb(NE_BASE + NE_PROM);
        let isr = inb(NE_BASE + NE_ISR);
        isr & 0x80 != 0
    }
}

// ---------------- 对外接口 (Ada / Rust 调用) ----------------
static mut NIC_PRESENT: bool = false;
static mut NIC_MAC: [u8; 6] = [0; 6];
static mut NIC_PCI: PciNic = PciNic { vendor: 0, device: 0, bus: 0, dev: 0, kind: "", bar0: 0 };

fn hex_u16(v: u16) {
    const H: &[u8; 16] = b"0123456789ABCDEF";
    let mut s = [0u8; 4];
    s[0] = H[((v >> 12) & 0xF) as usize];
    s[1] = H[((v >> 8) & 0xF) as usize];
    s[2] = H[((v >> 4) & 0xF) as usize];
    s[3] = H[(v & 0xF) as usize];
    // 通过 USB 串口与 VGA 由 kernel 侧提供, 这里改用 kernel 的 emit 函数指针
    // 为了解耦, 由 dracokn.rs 侧负责打印 (见 print_nic_report)
}

/// 初始化网卡驱动: 依次尝试 PCI 枚举 → NE2000
#[no_mangle]
pub extern "C" fn draco_nic_init() -> u32 {
    unsafe {
        NIC_PRESENT = false;
    }
    if let Some(p) = pci_scan_nics() {
        unsafe {
            NIC_PCI = p;
            NIC_PRESENT = true;
        }
        return 1;
    }
    if ne2000_probe() {
        let mac = ne2000_read_prom();
        unsafe {
            NIC_MAC = mac;
            NIC_PRESENT = true;
            NIC_PCI = PciNic { vendor: 0x10EC, device: 0x8029, bus: 0, dev: 0, kind: "NE2000 (ISA 0x300)", bar0: 0 };
        }
        return 2;
    }
    0
}

#[no_mangle]
pub extern "C" fn draco_nic_present() -> u32 {
    unsafe { if NIC_PRESENT { 1 } else { 0 } }
}


/// Intel e1000: 从 BAR0 MMIO 读 RAL0(0x5400)/RAH0(0x5404) 拿 MAC
fn e1000_read_mac(bus: u8, dev: u8) -> Option<[u8; 6]> {
    let bar0 = pci_read32(bus, dev, 0, 0x10) & 0xFFFF_FFF0;
    if bar0 == 0 { return None; }
    // 确保 bus master + mem space 打开
    let cmd = pci_read32(bus, dev, 0, 0x04);
    unsafe {
        outl(PCI_ADDR, 0x8000_0000 | ((bus as u32) << 16) | ((dev as u32) << 11) | 0x04);
        outl(PCI_DATA, cmd | 0x6);
    }
    let ral = unsafe { read_volatile((bar0 + 0x5400) as *const u32) };
    let rah = unsafe { read_volatile((bar0 + 0x5404) as *const u32) };
    if ral == 0 && rah == 0 { return None; }
    let mut mac = [0u8; 6];
    mac[0] = (ral & 0xFF) as u8;
    mac[1] = ((ral >> 8) & 0xFF) as u8;
    mac[2] = ((ral >> 16) & 0xFF) as u8;
    mac[3] = ((ral >> 24) & 0xFF) as u8;
    mac[4] = (rah & 0xFF) as u8;
    mac[5] = ((rah >> 8) & 0xFF) as u8;
    Some(mac)
}

/// 读 MAC: e1000 用 MMIO, 其他用 NE2000 PROM
#[no_mangle]
pub extern "C" fn draco_nic_read_mac(out: *mut u8) -> u32 {
    unsafe {
        if !NIC_PRESENT { return 0; }
        if NIC_PCI.vendor == 0x8086 {
            if let Some(mac) = e1000_read_mac(NIC_PCI.bus, NIC_PCI.dev) {
                NIC_MAC = mac;
            }
        }
        let mut i = 0;
        while i < 6 { write_volatile(out.add(i), NIC_MAC[i]); i += 1; }
        1
    }
}

/// 返回 MAC 的 6 字节放到 out 指针
#[no_mangle]
pub extern "C" fn draco_nic_mac(out: *mut u8) {
    unsafe {
        let mut i = 0;
        while i < 6 {
            write_volatile(out.add(i), NIC_MAC[i]);
            i += 1;
        }
    }
}

/// 返回 PCI vendor<<16 | device, 无卡返回 0xFFFF_FFFF
#[no_mangle]
pub extern "C" fn draco_nic_id() -> u32 {
    unsafe {
        if !NIC_PRESENT { return 0xFFFF_FFFF; }
        ((NIC_PCI.vendor as u32) << 16) | (NIC_PCI.device as u32)
    }
}

/// 返回名字字符串指针 (空串表示未知)
#[no_mangle]
pub extern "C" fn draco_nic_name() -> *const u8 {
    unsafe { NIC_PCI.kind.as_ptr() }
}

#[allow(dead_code)]
fn _keep_hex(v: u16) -> u32 { hex_u16(v); v as u32 }
