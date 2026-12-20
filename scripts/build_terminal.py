#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""build_terminal.py — 把 web/index.html + style.css + app.js + 字体 合成单文件
web/aaros-terminal.html（KIOSK 读的 \\boot\\aaros.html 就是它）。

用法: python3 scripts/build_terminal.py [webdir]
"""
import base64
import os
import re
import sys

def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), '..', 'web')
    root = os.path.abspath(root)
    html = open(os.path.join(root, 'index.html'), encoding='utf-8').read()
    css  = open(os.path.join(root, 'style.css'), encoding='utf-8').read()
    js   = open(os.path.join(root, 'app.js'), encoding='utf-8').read()
    font_path = os.path.join(root, 'fonts', 'UbuntuSansMono-Bold.ttf')
    font_b64 = base64.b64encode(open(font_path, 'rb').read()).decode('ascii')

    # 1) 去掉外部 <link rel="stylesheet">，把 css 内联
    html = re.sub(r'<link[^>]+rel="stylesheet"[^>]*>\s*', '', html, count=1)
    # 2) 去掉本地 @font-face（改用 base64 版本）
    html = re.sub(r'<style>\s*@font-face\s*\{.*?\}\s*</style>\s*', '', html, count=1, flags=re.S)

    font_face = (
        "<style>\n@font-face{font-family:'Ubuntu Sans Mono';"
        "src:url(data:font/ttf;base64," + font_b64 + ") format('truetype');"
        "font-weight:400 700;font-display:swap;}\n</style>\n"
    )
    css_block = "<style>\n" + css + "\n</style>\n"

    # 3) 把 <script src="app.js..."></script> 换成内联 <script>
    js_block = "<script>\n" + js + "\n</script>"
    html2 = re.sub(r'<script\s+src="app\.js[^"]*"\s*>\s*</script>',
                   lambda m: js_block, html, count=1)

    # 4) 注入 font-face + css（放在 </head> 前）
    html2 = html2.replace('</head>', font_face + css_block + '</head>', 1)

    out = os.path.join(root, 'aaros-terminal.html')
    with open(out, 'w', encoding='utf-8') as f:
        f.write(html2)
    print('built %s (%d bytes)' % (out, len(html2.encode('utf-8'))))

if __name__ == '__main__':
    main()
