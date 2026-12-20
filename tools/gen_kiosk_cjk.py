#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""gen_kiosk_cjk.py — 把思源黑体 (Noto Sans CJK SC) 栅格化成 16x16 点阵字库
供 UEFI KIOSK 渲染器 (boot/efi/kiosk.c) 使用。

输出: boot/efi/kiosk_cjk.h
  - KIOSK_CJK_GW = 16  (字宽像素)
  - KIOSK_CJK_GH = 16  (字高像素)
  - KIOSK_CJK_N  = 表长
  - KIOSK_CJK_CP[]  : 码点数组 (升序)
  - KIOSK_CJK_BIT[] : 每字 16 字节 (每字节一行, bit7 = 最左)

字集 = ASCII 0x20..0x7E + GB2312 常用汉字(6763) + kiosk.c 文案 +
       HTML <pre id=kiosk> 里的字符 + --extra 追加的字符。

用法:
  python3 tools/gen_kiosk_cjk.py                 # 默认: 含 GB2312 全部常用汉字
  python3 tools/gen_kiosk_cjk.py --level core    # 精简: 仅 KIOSK 文案用到的字
  python3 tools/gen_kiosk_cjk.py --extra "你好"  # 在字集里额外加字
  python3 tools/gen_kiosk_cjk.py --level core --extra "龙骁"  # 精简+追加
"""
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..'))

def find_font():
    """查找 Noto Sans CJK Regular TTC；不同发行版路径不同，逐个尝试。"""
    candidates = [
        '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',   # Debian/Ubuntu
        '/usr/share/fonts/noto/NotoSansCJK-Regular.ttc',            # 旧路径/Fedora
        '/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc',        # Arch
        '/usr/share/fonts/opentype/noto/NotoSansCJKsc-Regular.otf', # 仅 SC 的发行版
        os.environ.get('KIOSK_CJK_FONT', ''),                        # 手动覆盖
    ]
    for p in candidates:
        if p and os.path.isfile(p):
            return p
    raise SystemExit(
        '找不到 Noto Sans CJK 字体。请安装 fonts-noto-cjk，或用环境变量 '
        'KIOSK_CJK_FONT=/path/to/NotoSansCJK-Regular.ttc 指定。')

FONT_TTC = find_font()
FONT_INDEX = 2          # Noto Sans CJK SC Regular
FONT_SIZE = 15          # 15px 在 16x16 框里刚好放得下
GW = GH = 16

# KIOSK 桌面 UI 文案 (中文) —— 与 boot/efi/kiosk.c 中 draw_text 字面量保持一致
UI_TEXTS = [
    "AAROS", "DracoKN 内核 v0.1", "终端", "内核", "包", "星座",
    "i386 / x86_64 UEFI", "draco-star — user@AAROS: /", "Ada × 汇编 × Rust",
    "系统", "发行版", "架构", "包管理", "快捷", "状态",
    "就绪", "输入 he 看帮助 · ru --R 藏了东西", "用户",
    "可执行文件 未安装", "提示", "版本",
]


def gb2312_hanzi():
    """GB2312 全部汉字: 一级 3755 (常用) + 二级 3008 (次常用) = 6763 字。
    通过区位码解码生成，无需外部字表文件。"""
    chars = set()
    for lead in range(0xB0, 0xF8):          # 0xB0..0xF7 = 一级+二级汉字区
        for trail in range(0xA1, 0xFF):
            try:
                c = bytes((lead, trail)).decode('gb2312')
            except UnicodeDecodeError:
                continue
            if '\u4e00' <= c <= '\u9fff':     # 只保留 CJK 统一表意文字
                chars.add(c)
    return chars


def collect_chars(level='full'):
    """level='full': 含 GB2312 常用汉字; 'core': 仅 KIOSK 文案用到的字。"""
    chars = set(chr(c) for c in range(0x20, 0x7F))
    for t in UI_TEXTS:
        chars.update(t)
    # HTML kiosk splash
    try:
        s = open(os.path.join(ROOT, 'web', 'index.html'), encoding='utf-8').read()
        i = s.index('<pre id="kiosk"', s.index('-->'))
        j = s.index('</pre>', i)
        chars.update(s[i:j])
    except Exception:
        pass
    # also anything non-ascii in kiosk.c string literals
    try:
        k = open(os.path.join(ROOT, 'boot', 'efi', 'kiosk.c'), encoding='utf-8').read()
        for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', k):
            chars.update(m.group(1))
    except Exception:
        pass
    # 常用汉字集 (默认开启)
    if level != 'core':
        chars |= gb2312_hanzi()
    return sorted(c for c in chars if ord(c) >= 0x20 and c not in '\n\r')


def render(ch, font):
    im = Image.new('L', (GW, GH), 0)
    d = ImageDraw.Draw(im)
    bb = d.textbbox((0, 0), ch, font=font)
    w = bb[2] - bb[0]
    h = bb[3] - bb[1]
    # 居中放置 (CJK 宽字填满, ASCII 也居中, 保持一致基线)
    x = (GW - w) // 2 - bb[0]
    y = (GH - h) // 2 - bb[1]
    d.text((x, y), ch, font=font, fill=255)
    px = im.load()
    rows = []
    for r in range(GH):
        b = 0
        for c in range(GW):
            if px[c, r] > 110:
                b |= (0x8000 >> c)
        rows.append(b)
    return rows


def main():
    extra = ''
    if '--extra' in sys.argv:
        extra = sys.argv[sys.argv.index('--extra') + 1]
    level = 'full'
    if '--level' in sys.argv:
        level = sys.argv[sys.argv.index('--level') + 1]
        if level not in ('full', 'core'):
            raise SystemExit('--level 只接受 full 或 core')
    chars = collect_chars(level)
    if extra:
        chars = sorted(set(chars) | set(extra))
    font = ImageFont.truetype(FONT_TTC, FONT_SIZE, index=FONT_INDEX)

    out = []
    out.append('/* 自动生成: tools/gen_kiosk_cjk.py — 不要手改 */')
    out.append('/* 字形来源: Noto Sans CJK SC (思源黑体) — SIL Open Font License 1.1 */')
    out.append('/* © 2014-2021 Adobe (http://www.adobe.com/) */')
    out.append('#ifndef KIOSK_CJK_H')
    out.append('#define KIOSK_CJK_H')
    out.append('#include <stdint.h>')
    out.append('#define KIOSK_CJK_GW %d' % GW)
    out.append('#define KIOSK_CJK_GH %d' % GH)
    out.append('#define KIOSK_CJK_N %d' % len(chars))
    out.append('static const uint32_t KIOSK_CJK_CP[KIOSK_CJK_N] = {')
    line = '   '
    for c in chars:
        it = ' 0x%04X,' % ord(c)
        if len(line) + len(it) > 100:
            out.append(line); line = '   '
        line += it
    out.append(line)
    out.append('};')
    out.append('static const uint16_t KIOSK_CJK_BIT[KIOSK_CJK_N][%d] = {' % GH)
    for c in chars:
        rows = render(c, font)
        out.append('  { ' + ','.join('0x%04X' % b for b in rows) + ' }, /* %s */' % c)
    out.append('};')
    out.append('#endif')
    dest = os.path.join(ROOT, 'boot', 'efi', 'kiosk_cjk.h')
    with open(dest, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out) + '\n')
    print('wrote %s : %d glyphs' % (dest, len(chars)))


if __name__ == '__main__':
    main()
