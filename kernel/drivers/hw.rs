// ============================================================
//  DracoKN - kernel/drivers/hw.rs
//  硬件信息读取 (no_std, 兼容 i686 target, 不使用 SSE)
//    * CPUID: 厂商字符串 / 型号 / 家族 / 逻辑核心数
//    * 内存: CMOS 常规内存 + 扩展内存 (KB), 保守探测
//    * 磁盘: ATA/ATAPI 主通道存在性探测 (端口 0x1F0/0x176)
//    * 显卡/framebuffer: 由 htmlctl 传入的 GOP 信息
//    * 时钟: RTC (由 htmlctl cmos_read 读取)
// ============================================================

// ---- CPUID ----
// x86-64 下 LLVM 保留 rbx (不能做 asm 操作数), 所以用 push/pop rbx 手工保存,
// 用 `xchg {b}, ebx` 把 ebx 取出到普通寄存器。32 位/64 位目标都能编译。
#[inline(always)]
unsafe fn cpuid(leaf: u32, sub: u32) -> [u32; 4] {
    let mut a = leaf;
    let mut c = sub;
    let mut b: u32;
    let mut d: u32;
    #[cfg(target_arch = "x86_64")]
    core::arch::asm!(
        "push rbx",
        "cpuid",
        "mov {b:e}, ebx",
        "pop rbx",
        b = out(reg) b,
        inout("eax") a,
        inout("ecx") c,
        out("edx") d,
        options(nomem, nostack),
    );
    #[cfg(target_arch = "x86")]
    core::arch::asm!(
        "push ebx",
        "cpuid",
        "mov {b:e}, ebx",
        "pop ebx",
        b = out(reg) b,
        inout("eax") a,
        inout("ecx") c,
        out("edx") d,
        options(nomem, nostack),
    );
    [a, b, c, d]
}

/// 厂商字符串 12 字节: CPUID leaf 0 的 EBX/EDX/ECX 拼接 (小端序)
/// 返回 ASCII 字节 (如 "GenuineIntel" / "AuthenticAMD" / "QEMU")
pub fn cpu_vendor() -> [u8; 13] {
    let r = unsafe { cpuid(0, 0) };
    let words = [r[1], r[3], r[2]];
    let mut out = [0u8; 13];
    let mut k = 0usize;
    for w in words.iter() {
        for b in 0..4u32 {
            let ch = ((*w >> (b * 8)) & 0xFF) as u8;
            if ch == 0 { break; }
            out[k] = ch;
            k += 1;
        }
    }
    out[k] = 0;
    out
}

#[derive(Clone, Copy)]
pub struct CpuInfo {
    pub vendor: [u8; 13],
    pub family: u32,
    pub model: u32,
    pub stepping: u32,
    pub max_leaf: u32,
    pub logical_cpus: u32,
}

pub fn cpu_info() -> CpuInfo {
    let v = cpu_vendor();
    let l0 = unsafe { cpuid(0, 0) };
    let max_leaf = l0[0];
    let l1 = unsafe { cpuid(1, 0) };
    let eax = l1[0];
    let stepping = eax & 0xF;
    let model = (eax >> 4) & 0xF;
    let family = (eax >> 8) & 0xF;
    let ext_family = (eax >> 20) & 0xFF;
    let ext_model = (eax >> 16) & 0xF;
    let fam = if family == 0xF { family + ext_family } else { family };
    let modl = if family == 0x6 || family == 0xF { (ext_model << 4) | model } else { model };
    // leaf 1 EBX bits 16..23 = APIC ID 中的逻辑处理器数 (BHT)
    let mut logical = if max_leaf >= 1 { (l1[1] >> 16) & 0xFF } else { 1 };
    if logical == 0 { logical = 1; }
    // 优先用 leaf 4 的确定性缓存拓扑? 简化: 若 leaf 1 报 0 则用 1
    CpuInfo {
        vendor: v,
        family: fam,
        model: modl,
        stepping,
        max_leaf,
        logical_cpus: logical,
    }
}

// CMOS 读写用端口辅助 (从 htmlctl 复制的极简实现, 独立于其它模块)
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
unsafe fn cmos_read(reg: u8) -> u8 {
    outb(0x70, reg);
    inb(0x71)
}

#[derive(Clone, Copy)]
pub struct MemInfo {
    pub conventional_kb: u32,  // 0..640K 之间的常规内存
    pub extended_kb: u32,      // 1M 以上的扩展内存 (CMOS, 上限 ~64MB)
    pub total_kb: u32,
}

pub unsafe fn mem_info() -> MemInfo {
    let conv = ((cmos_read(0x15) as u32) << 8) | cmos_read(0x14) as u32;
    let ext = ((cmos_read(0x17) as u32) << 8) | cmos_read(0x16) as u32;
    MemInfo {
        conventional_kb: conv,
        extended_kb: ext,
        total_kb: conv + ext + 1024, // +640K..1M 的 384K 保留区近似
    }
}

#[derive(Clone, Copy)]
pub struct DiskInfo {
    pub primary_master: bool,
    pub primary_slave: bool,
    pub secondary_master: bool,
}

/// ATA 通道存在性探测: 读状态端口 0x1F7 / 0x177, 非 0xFF 视为控制器存在
pub unsafe fn disk_info() -> DiskInfo {
    {
        let pm = inb(0x1F7) != 0xFF;
        let ps = inb(0x1F7 + 0x80) != 0xFF; // 0x177
        let sm = inb(0x177) != 0xFF;
        DiskInfo { primary_master: pm, primary_slave: ps, secondary_master: sm }
    }
}

/// 把整数转十进制写入 buf, 返回长度 (不依赖 fmt)
pub fn utoa(v: u32, buf: &mut [u8]) -> usize {
    if v == 0 {
        if !buf.is_empty() { buf[0] = b'0'; return 1; }
        return 0;
    }
    let mut tmp = [0u8; 10];
    let mut n = 0usize;
    let mut x = v;
    while x > 0 && n < tmp.len() {
        tmp[n] = b'0' + (x % 10) as u8;
        x /= 10;
        n += 1;
    }
    let mut k = 0usize;
    while n > 0 && k < buf.len() {
        n -= 1;
        buf[k] = tmp[n];
        k += 1;
    }
    k
}
