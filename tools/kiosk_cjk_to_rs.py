#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""kiosk_cjk_to_rs.py — 把 boot/efi/kiosk_cjk.h (C 字模表) 转成 kernel/htmlctl_font.rs

用法: python3 tools/kiosk_cjk_to_rs.py
输出: kernel/htmlctl_font.rs (CJK 16x16 u16 表 + ASCII 8x16 u8 表 + 查找函数)
"""
import re
import os

ROOT = os.path.dirname(os.path.abspath(os.path.join(__file__, '..')))
HDR = os.path.join(ROOT, 'boot', 'efi', 'kiosk_cjk.h')
OUT = os.path.join(ROOT, 'kernel', 'htmlctl_font.rs')


def rows(txt, kind):
    vals = [int(x, 16) for x in txt.split(',')]
    if kind == 'u16':
        return ','.join('0x%04X' % v for v in vals)
    return ','.join('0x%02X' % v for v in vals)


def main():
    src = open(HDR, encoding='utf-8').read()

    m = re.search(r'KIOSK_CJK_CP\[KIOSK_CJK_N\]\s*=\s*\{(.*?)\};', src, re.S)
    cps = re.findall(r'0x[0-9A-Fa-f]+', m.group(1))
    m = re.search(r'KIOSK_CJK_BIT\[KIOSK_CJK_N\]\[16\]\s*=\s*\{(.*?)\};', src, re.S)
    bits16 = re.findall(r'\{\s*(0x[0-9A-Fa-f]+(?:\s*,\s*0x[0-9A-Fa-f]+){15})\s*\}', m.group(1))
    m = re.search(r'KIOSK_ASCII_BIT\[95\]\[16\]\s*=\s*\{(.*?)\};', src, re.S)
    bits8 = re.findall(r'\{\s*(0x[0-9A-Fa-f]+(?:\s*,\s*0x[0-9A-Fa-f]+){15})\s*\}', m.group(1))

    o = []
    o.append('// 自动生成: tools/kiosk_cjk_to_rs.py — 不要手改')
    o.append('// 字形来源: Noto Sans CJK SC (思源黑体) + Noto Sans Mono Bold — SIL OFL 1.1')
    o.append('// CJK: 16x16 u16 行 (bit15=最左); ASCII: 8x16 u8 行 (bit7=最左)')
    o.append('')
    o.append('pub const CJK_GW: i32 = 16;')
    o.append('pub const CJK_GH: usize = 16;')
    o.append('pub const ASCII_GW: i32 = 8;')
    o.append('pub const ASCII_GH: usize = 16;')
    o.append('')
    o.append('pub static CJK_CP: [u32; %d] = [' % len(cps))
    for i in range(0, len(cps), 16):
        o.append('    ' + ','.join(cps[i:i + 16]) + ',')
    o.append('];')
    o.append('pub static CJK_BIT: [[u16; 16]; %d] = [' % len(bits16))
    for t in bits16:
        o.append('    [' + rows(t, 'u16') + '],')
    o.append('];')
    o.append('pub static ASCII_BIT: [[u8; 16]; %d] = [' % len(bits8))
    for t in bits8:
        o.append('    [' + rows(t, 'u8') + '],')
    o.append('];')
    o.append('')
    o.append("/// 码点 -> CJK 字形位图 (二分查找)")
    o.append("pub fn cjk_lookup(cp: u32) -> Option<&'static [u16; 16]> {")
    o.append('    let mut lo = 0usize;')
    o.append('    let mut hi = CJK_CP.len();')
    o.append('    while lo < hi {')
    o.append('        let mid = (lo + hi) / 2;')
    o.append('        if CJK_CP[mid] == cp { return Some(&CJK_BIT[mid]); }')
    o.append('        if CJK_CP[mid] < cp { lo = mid + 1 } else { hi = mid }')
    o.append('    }')
    o.append('    None')
    o.append('}')
    open(OUT, 'w', encoding='utf-8').write('\n'.join(o) + '\n')
    print('wrote %s: cjk=%d ascii=%d' % (OUT, len(bits16), len(bits8)))


if __name__ == '__main__':
    main()
