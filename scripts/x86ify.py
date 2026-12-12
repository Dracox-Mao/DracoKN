#!/usr/bin/env python3
# ============================================================
#  DracoKN - scripts/x86ify.py  (最终版 v5)
#  GNAT(AArch64) 汇编片段 -> x86-32 可运行汇编
#
#  寄存器模型: 虚拟寄存器文件 (VRF)  —— 驻留 .bss, %edi 为基址
#     x0..x30 / w0..w30  ->  VRF + n*8
#  指令模型: 一律经 %eax/%edx 中转, 无寄存器分配
#  标签模型: 所有 .L 标签补单元后缀, .LC 字符串与重定位标签同样补后缀,
#            .LANCHOR0 统一改为 LANCHOR<unit>
# ============================================================

import re
import sys

UNH = []
RNUM = {}
for _i in range(31):
    RNUM['x%d' % _i] = _i
    RNUM['w%d' % _i] = _i
RNUM['xzr'] = 31
RNUM['wzr'] = 31
RNUM['sp'] = 32


def split_ops(s):
    out, depth, cur = [], 0, ''
    for ch in s:
        if ch == '[':
            depth += 1
        elif ch == ']':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def rnum(op):
    return RNUM.get(op.strip())


def simm(op):
    o = op.strip()
    if not o:
        return None
    if o.startswith('#'):
        o = o[1:]
    o = o.replace(' ', '')
    if re.fullmatch(r'-?0x[0-9a-fA-F]+|-?\d+', o):
        v = int(o, 0)
        if v >= 0x80000000:
            v -= 0x100000000
        return v
    return None


def mem(op):
    o = op.strip()
    if not (o.startswith('[') and o.endswith(']')):
        return None
    parts = split_ops(o[1:-1])
    rn = rnum(parts[0])
    if rn is None:
        return None
    off = simm(parts[1]) if len(parts) > 1 else 0
    return rn, (off or 0)


def LV(n):
    if n == 30:
        return "8(%edi)"          # lsr 存于 +8
    if n == 31:
        return "256(%edi)"        # xzr 零槽
    if n == 32:
        return "264(%edi)"        # sp -> 帧基址
    return '%d(%%edi)' % (16 + n * 8)


def header_name(u):
    """Ada 过程名要用 Ada 命名修饰, GNAT 内部统一为 _ada_<unit>"""
    return '_ada_' + u.replace('-', '_')


def rename_label(lbl, unit):
    """把所有内部标签按单元命名空间重写"""
    if lbl == header_name(unit):
        return lbl   # 过程名本身保持
    if lbl in ('.LANCHOR0', '.Lanchor0'):
        return 'LANCHOR' + unit
    if lbl.startswith('.LC'):
        return '.LC%s_%s' % (unit, lbl[3:])
    if lbl.startswith('.L'):
        return '%s_%s' % (lbl, unit)
    return lbl


def rename_operand(o, unit):
    """重写操作数里出现的标签引用"""
    o = o.strip()
    if o in ('.LANCHOR0', '.Lanchor0'):
        return 'LANCHOR' + unit
    m = re.match(r'^(\.LC\d+)([+-]\d+)?$', o)
    if m:
        return '.LC%s_%s%s' % (unit, m.group(1)[3:], m.group(2) or '')
    if o.startswith('.L'):
        return '%s_%s' % (o, unit)
    m = re.match(r'^(:lo12:)(.*)$', o)
    if m:
        return 'LO12:' + rename_operand(m.group(2), unit)
    return o


def conv(mn, ops, unit):
    if mn == 'ret':
        return ['ret']
    if mn == 'nop':
        return ['nop']
    if not ops:
        return None

    # ---- 传送 ----
    if mn in ('mov', 'movz', 'movn', 'movk'):
        if len(ops) < 2:
            return None
        d = rnum(ops[0])
        if d is None or d == 31:
            return None
        s = rnum(ops[1])
        v = simm(ops[1])
        if mn == 'mov':
            if s is not None:
                if s == 31:
                    return ['movl $0, ' + LV(d)]
                return ['movl %s, %%eax' % LV(s), 'movl %%eax, ' + LV(d)]
            if v is not None:
                return ['movl $%d, ' % v + LV(d)]
            return None
        if mn == 'movz':
            return ['movl $%d, ' % v + LV(d)] if v is not None else None
        if mn == 'movn':
            return ['movl $%d, ' % ((~v) & 0xFFFFFFFF) + LV(d)] if v is not None else None
        if mn == 'movk':
            if v is None:
                return None
            sh = _shift(ops[2]) if len(ops) > 2 else 0
            val = (v & 0xFFFF) << sh
            return ['orl $%d, ' % val + LV(d)] if val else []
        return None

    # ---- 地址 ----
    if mn == 'adrp':
        d = rnum(ops[0])
        return ['movl $%s, ' % ops[1] + LV(d)] if d is not None else None

    if mn == 'add' and len(ops) == 3 and ops[2].startswith('LO12:'):
        d, a = rnum(ops[0]), rnum(ops[1])
        if d is None or a is None:
            return None
        lbl = ops[2][5:]
        return ['movl %s, %%eax' % LV(a), 'leal %s(%%eax), %%eax' % lbl,
                'movl %%eax, ' + LV(d)]

    # ---- 比较 ----
    if mn in ('cmp', 'cmn'):
        a = rnum(ops[0])
        if a is None or len(ops) < 2:
            return None
        out = ['movl %s, %%eax' % LV(a)]
        b = rnum(ops[1])
        bi = simm(ops[1])
        if b is not None:
            out.append('cmpl %s, %%eax' % LV(b))
        elif bi is not None:
            out.append('cmpl $%d, %%eax' % bi)
        else:
            return None
        return out

    # ---- 加减 ----
    if mn in ('add', 'sub', 'adds', 'subs'):
        d, a = rnum(ops[0]), rnum(ops[1])
        if d is None or d == 31 or a is None:
            return None
        opn = 'addl' if mn in ('add', 'adds') else 'subl'
        b = rnum(ops[2]) if len(ops) > 2 else None
        bi = simm(ops[2]) if len(ops) > 2 else None
        sh = _shift(ops[3]) if len(ops) > 3 else 0
        out = []
        if b is not None:
            out.append('movl %s, %%eax' % LV(b))
            if sh:
                out.append('shll $%d, %%eax' % sh)
            out.append('%s %s, %%eax' % (opn, LV(a)))
        elif bi is not None:
            out.append('movl %s, %%eax' % LV(a))
            out.append('%s $%d, %%eax' % (opn, bi))
        else:
            return None
        out.append('movl %%eax, ' + LV(d))
        return out

    # ---- 扩展 ----
    if mn in ('sxtw', 'uxtw', 'sxtb', 'sxth', 'uxtb', 'uxth'):
        d, s = rnum(ops[0]), rnum(ops[1])
        if d is None or s is None:
            return None
        if mn == 'uxtw':
            return ['movl %s, %%eax' % LV(s), 'movl %%eax, ' + LV(d)]
        if mn == 'sxtw':
            return ['movl %s, %%eax' % LV(s), 'cltd', 'movl %%eax, ' + LV(d)]
        ins = {'sxtb': 'movsbl', 'sxth': 'movswl', 'uxtb': 'movzbl',
               'uxth': 'movzwl'}[mn]
        return ['%s %s, %%eax' % (ins, LV(s)), 'movl %%eax, ' + LV(d)]

    # ---- 逻辑 ----
    if mn in ('and', 'ands', 'orr', 'eor', 'bic', 'orn'):
        d, a = rnum(ops[0]), rnum(ops[1])
        if d is None or d == 31 or a is None:
            return None
        opn = {'and': 'andl', 'ands': 'andl', 'orr': 'orl', 'eor': 'xorl',
               'bic': 'andl', 'orn': 'orl'}[mn]
        b = rnum(ops[2]) if len(ops) > 2 else None
        bi = simm(ops[2]) if len(ops) > 2 else None
        out = []
        if b is not None:
            out.append('movl %s, %%eax' % LV(b))
            if mn in ('bic', 'orn'):
                out.append('notl %%eax')
            out.append('%s %s, %%eax' % (opn, LV(a)))
        elif bi is not None:
            out.append('movl %s, %%eax' % LV(a))
            if mn in ('bic', 'orn'):
                out.append('andl $%d, %%eax' % ((~bi) & 0xFFFFFFFF))
            else:
                out.append('%s $%d, %%eax' % (opn, bi))
        else:
            return None
        out.append('movl %%eax, ' + LV(d))
        return out
    if mn in ('csneg', 'csinc', 'csinv', 'csneg'):
        # csneg d, a, b, cond  -> d = cond ? a : -b
        d, a, b = rnum(ops[0]), rnum(ops[1]), rnum(ops[2])
        cc = ops[3] if len(ops) > 3 else ''
        if None in (d, a, b):
            return None
        neg = 'negl' if mn == 'csneg' else ('incl' if mn == 'csinc' else 'notl')
        jcc = {'ge': 'jl', 'lt': 'jge', 'eq': 'jne', 'ne': 'je', 'gt': 'jle',
               'le': 'jg', 'hi': 'jbe', 'hs': 'jb', 'lo': 'jae'}.get(cc, 'jl')
        # AArch64 条件成立即取 a; 否则取 -b。翻转条件来实现
        jcc = {'jl': 'jge', 'jge': 'jl', 'jne': 'je', 'je': 'jne', 'jle': 'jg',
               'jg': 'jle', 'jbe': 'ja', 'jb': 'jae', 'ja': 'jbe', 'jae': 'jb'}.get(jcc, 'jge')
        return ['movl %s, %%eax' % LV(a), 'movl %s, %%edx' % LV(b),
                '%s %%edx' % neg, '%s 1f' % jcc, 'movl %s, %%edx' % LV(b),
                '1:', 'movl %%edx, ' + LV(d)]
    if mn == 'mvn':
        d, s = rnum(ops[0]), rnum(ops[1])
        if d is None or s is None:
            return None
        return ['movl %s, %%eax' % LV(s), 'notl %%eax', 'movl %%eax, ' + LV(d)]
    if mn == 'neg':
        d, s = rnum(ops[0]), rnum(ops[1])
        if d is None or s is None:
            return None
        return ['movl %s, %%eax' % LV(s), 'negl %%eax', 'movl %%eax, ' + LV(d)]

    # ---- 移位 ----
    if mn in ('lsl', 'lsr', 'asr'):
        d, s = rnum(ops[0]), rnum(ops[1])
        sh = simm(ops[2]) if len(ops) > 2 else None
        if d is None or s is None or sh is None:
            return None
        ins = {'lsl': 'shll', 'lsr': 'shrl', 'asr': 'sarl'}[mn]
        return ['movl %s, %%eax' % LV(s), '%s $%d, %%eax' % (ins, sh),
                'movl %%eax, ' + LV(d)]

    # ---- 乘除 ----
    if mn == 'mul':
        d, a, b = (rnum(x) for x in ops[:3])
        if None in (d, a, b):
            return None
        return ['movl %s, %%eax' % LV(a), 'imull %s, %%eax' % LV(b),
                'movl %%eax, ' + LV(d)]
    if mn == 'madd':
        d, a, b, c = (rnum(x) for x in ops[:4])
        if None in (d, a, b, c):
            return None
        return ['movl %s, %%eax' % LV(a), 'imull %s, %%eax' % LV(b),
                'addl %s, %%eax' % LV(c), 'movl %%eax, ' + LV(d)]
    if mn == 'msub':
        d, a, b, c = (rnum(x) for x in ops[:4])
        if None in (d, a, b, c):
            return None
        return ['movl %s, %%eax' % LV(a), 'imull %s, %%eax' % LV(b),
                'negl %%eax', 'addl %s, %%eax' % LV(c), 'movl %%eax, ' + LV(d)]
    if mn in ('udiv', 'sdiv'):
        d, a, b = (rnum(x) for x in ops[:3])
        if None in (d, a, b):
            return None
        return ['movl %s, %%eax' % LV(a),
                'xorl %%edx, %%edx' if mn == 'udiv' else 'cltd',
                ('divl ' if mn == 'udiv' else 'idivl ') + LV(b),
                'movl %%eax, ' + LV(d)]
    if mn == 'umull':
        # umull xD, wA, wB : 32x32 -> 64 位, 取低 32 位
        d, a, b = (rnum(x) for x in ops[:3])
        if None in (d, a, b):
            return None
        return ['movl %s, %%eax' % LV(a), 'mull %s' % LV(b),
                'movl %%eax, ' + LV(d)]
    if mn in ('smull', 'umull2', 'smull2'):
        d, a, b = (rnum(x) for x in ops[:3])
        if None in (d, a, b):
            return None
        return ['movl %s, %%eax' % LV(a), 'imull %s, %%eax' % LV(b),
                'movl %%eax, ' + LV(d)]
    if mn == 'umulh':
        d, a, b = (rnum(x) for x in ops[:3])
        if None in (d, a, b):
            return None
        return ['movl %s, %%eax' % LV(a), 'mull %s' % LV(b), 'movl %%edx, ' + LV(d)]

    # ---- 访存 ----
    if mn in ('ldr', 'ldrb', 'ldrh', 'ldrsb', 'ldrsh', 'ldrsw'):
        d = rnum(ops[0])
        if d is None or len(ops) < 2:
            return None
        if ops[1].startswith('='):
            return ['movl $%s, ' % ops[1][1:] + LV(d)]
        m = mem(ops[1])
        if m is None:
            return None
        rn, off = m
        ins = {'ldr': 'movl', 'ldrb': 'movzbl', 'ldrh': 'movzwl',
               'ldrsb': 'movsbl', 'ldrsh': 'movswl', 'ldrsw': 'movl'}[mn]
        return ['movl %s, %%edx' % LV(rn), '%s %d(%%edx), %%eax' % (ins, off),
                'movl %%eax, ' + LV(d)]
    if mn in ('str', 'strb', 'strh'):
        s = rnum(ops[0])
        m = mem(ops[1]) if len(ops) > 1 else None
        if s is None or m is None:
            return None
        rn, off = m
        if mn == 'str':
            return ['movl %s, %%eax' % LV(s), 'movl %s, %%edx' % LV(rn),
                    'movl %%eax, %d(%%edx)' % off]
        if mn == 'strb':
            return ['movl %s, %%eax' % LV(s), 'movl %s, %%edx' % LV(rn),
                    'movb %%al, %d(%%edx)' % off]
        return ['movl %s, %%eax' % LV(s), 'movl %s, %%edx' % LV(rn),
                'movw %%ax, %d(%%edx)' % off]
    if mn in ('ldp', 'stp'):
        r1, r2 = rnum(ops[0]), rnum(ops[1])
        op3 = ops[2] if len(ops) > 2 else ''
        if r1 is None or r2 is None or not op3.startswith('['):
            return None
        pre = op3.endswith('!')
        m = mem(op3[:-1] if pre else op3)
        if m is None:
            return None
        rn, off = m
        out = []
        if pre:
            out += ['movl %s, %%eax' % LV(rn), 'addl $%d, %%eax' % off,
                    'movl %%eax, ' + LV(rn)]
        if mn == 'stp':
            out += ['movl %s, %%eax' % LV(r1), 'movl %s, %%edx' % LV(rn),
                    'movl %%eax, %d(%%edx)' % off,
                    'movl %s, %%eax' % LV(r2), 'movl %s, %%edx' % LV(rn),
                    'movl %%eax, %d(%%edx)' % (off + 4)]
        else:
            out += ['movl %s, %%edx' % LV(rn), 'movl %d(%%edx), %%eax' % off,
                    'movl %%eax, ' + LV(r1),
                    'movl %s, %%edx' % LV(rn), 'movl %d(%%edx), %%eax' % (off + 4),
                    'movl %%eax, ' + LV(r2)]
        return out

    # ---- 跳转 ----
    if mn in ('b', 'bl'):
        return [('call ' if mn == 'bl' else 'jmp ') + ops[0]]
    JCC = {'beq': 'je', 'bne': 'jne', 'blt': 'jl', 'ble': 'jle', 'bgt': 'jg',
           'bge': 'jge', 'bhi': 'ja', 'blo': 'jb', 'bhs': 'jae', 'bls': 'jbe',
           'bmi': 'js', 'bpl': 'jns', 'bcs': 'jae', 'bcc': 'jb'}
    if mn in JCC:
        return ['%s %s' % (JCC[mn], ops[0])]
    if mn in ('cbz', 'cbnz'):
        r = rnum(ops[0])
        if r is None:
            return None
        j = 'je' if mn == 'cbz' else 'jne'
        return ['cmpl $0, %s' % LV(r), '%s %s' % (j, ops[1])]
    if mn in ('tbz', 'tbnz'):
        r = rnum(ops[0])
        bit = simm(ops[1])
        if r is None or bit is None:
            return None
        j = 'je' if mn == 'tbz' else 'jne'
        return ['movl %s, %%eax' % LV(r), 'testl $%d, %%eax' % (1 << bit),
                '%s %s' % (j, ops[2])]
    return None


def _shift(op):
    m = re.search(r'lsl\s*#?(\d+)', op) if op else None
    return int(m.group(1)) if m else 0


KEEP = re.compile(r'^(\.file|\.text|\.data|\.bss|\.section|\.global|\.globl|'
                  r'\.type|\.size|\.string|\.ascii|\.asciz|\.byte|\.word|'
                  r'\.long|\.quad|\.zero|\.skip|\.set|\.comm|\.local|\.rodata'
                  r'|\.pushsection|\.popsection)')

# 输出直译覆盖率: 统计本单元用到的助记符表
MNEMONIC_SET = set()

# 已知在 x86 上没有直接语义的指令 -> 直接拒绝(不生成代码)
FLAT_REJECT = {'brk', 'svc', 'hvc', 'smc', 'eret', 'mrs', 'msr', 'sys', 'sysl',
               'dc', 'ic', 'tlbi', 'hint', 'isb', 'dsb', 'dmb'}


def transform(text, unit):
    u = re.sub(r'[^A-Za-z0-9]', '_', unit)
    out = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith('#') or line.startswith('.cfi') or \
           line.startswith('.arch') or line.startswith('.ident') or \
           line.startswith('.note') or line.startswith('.p2align') or \
           line.startswith('.align') or line.startswith('.loc') or \
           line.startswith('.rodata'):
            continue
        if KEEP.match(line):
            if line.startswith('.set'):
                # .set .LANCHOR0, .+0  ->  .set LANCHOR<u>, .
                parts = line.split(None, 1)
                if len(parts) > 1:
                    l, r = parts[1].split(',', 1)
                    line = '.set\t%s,%s' % (rename_label(l.strip(), u),
                                             r.split('+')[0].strip())
            out.append(line)
            continue
        if line.endswith(':'):
            out.append(rename_label(line[:-1], u) + ':')
            continue
        m = re.match(r'^([a-z][a-z0-9.]*)\s*(.*)$', line)
        if not m:
            UNH.append(line)
            continue
        mn = m.group(1)
        MNEMONIC_SET.add(mn)
        rest = m.group(2).strip()
        ops = [rename_operand(o, u) for o in split_ops(rest)] if rest else []
        if mn in FLAT_REJECT:
            UNH.append('[unsupported] ' + line)
            continue
        res = conv(mn, ops, u)
        if res is None:
            UNH.append(line)
        else:
            for r in res:
                out.append('\t' + r.replace('%%', '%'))
    return '\n'.join(out)


if __name__ == '__main__':
    src = open(sys.argv[1]).read()
    out = transform(src, sys.argv[3] if len(sys.argv) > 3 else 'u')
    if len(sys.argv) > 2:
        open(sys.argv[2], 'w').write(out + '\n')
    else:
        sys.stdout.write(out)
    sys.stderr.write('mnemonics(%d): %s\n' % (len(MNEMONIC_SET),
                                        ' '.join(sorted(MNEMONIC_SET))))
    if UNH:
        sys.stderr.write('UNHANDLED %d:\n' % len(UNH))
        for x in UNH[:60]:
            sys.stderr.write('  ' + x + '\n')
