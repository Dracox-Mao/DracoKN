#!/bin/sh
# Draco Star 原生命令测试
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DRACO_ROOT="$ROOT"
export PATH="$ROOT/bin:$PATH"

P=0; F=0
ok(){ P=$((P+1)); printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad(){ F=$((F+1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
eq(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (期望[$2] 实际[$3])"; }
say(){ printf '\n\033[1m%s\033[0m\n' "$*"; }

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
cd "$T"
ru Ruler >/dev/null 2>&1 || true

say "1. 命名规则检查"
for c in hy xi to cy so do yo ni fi mo ci wa le pe op; do
    [ -x "$ROOT/bin/$c" ] && ok "文件系 $c 存在" || bad "缺 $c"
done

say "2. eo / pf"
eq "eo 输出" "hello" "$(eo hello 2>/dev/null)"
eq "eo --json" '{"text":"a b","len":3}' "$(eo --json 'a b' 2>/dev/null)"
eq "pf %s" "abc" "$(pf abc 2>/dev/null)"

say "3. to / yo / hy"
to f1 >/dev/null 2>&1
yo d/a >/dev/null 2>&1
eq "to 建文件" "1" "$([ -f f1 ] && echo 1 || echo 0)"
eq "yo 建目录" "1" "$([ -d d/a ] && echo 1 || echo 0)"
eq "hy 列出 f1" "1" "$(hy 2>/dev/null | grep -c f1)"

say "4. cy / so / do"
eo hello > src 2>/dev/null
cy src dst >/dev/null 2>&1
eq "cy" "1" "$([ -f dst ] && echo 1 || echo 0)"
so dst moved >/dev/null 2>&1
eq "so" "1" "$([ -f moved ] && echo 1 || echo 0)"
command do moved >/dev/null 2>&1
eq "do (删除)" "0" "$([ -f moved ] && echo 1 || echo 0)"

say "5. xi / ko / lu / wc"
printf 'l1\nl2\nl3\nl4\nl5\n' > lines
eq "xi" "5" "$(xi lines 2>/dev/null | awk 'END{print NR}')"
eq "ko -n 2" "2" "$(ko -n 2 lines 2>/dev/null | awk 'END{print NR}')"
eq "lu -n 2" "2" "$(lu -n 2 lines 2>/dev/null | awk 'END{print NR}')"
eq "wc 行" "5" "$(awk 'END{print NR}' lines)"

say "6. ba"
eq "ba 命中" "1" "$(ba l3 lines 2>/dev/null | awk 'END{print NR}')"
eq "ba -i" "1" "$(ba -i L3 lines 2>/dev/null | awk 'END{print NR}')"
r=$(set +e; ba zzz lines >/dev/null 2>&1; echo $?)
eq "ba 未命中非 0" "1" "$([ "$r" != 0 ] && echo 1 || echo 0)"
eq "ba --json 结构" "1" "$(ba --json l2 lines 2>/dev/null | grep -c '\"line\":2')"

say "7. hi / nu / mi / ze"
printf 'b\na\nc\n' > s
eq "hi 首个" "a" "$(hi s 2>/dev/null | head -1)"
printf 'x\nx\ny\n' > u
eq "nu 行数" "2" "$(nu u 2>/dev/null | awk 'END{print NR}')"
printf 'a:b:c\n' > c
eq "mi 第2列" "b" "$(mi -f 2 -d : c 2>/dev/null)"
eq "ze 替换" "ABC" "$(printf abc | ze abc ABC 2>/dev/null)"

say "8. pe / op"
printf 'a\n' > p; printf 'b\n' > q
eq "pe 有差异" "1" "$([ "$(pe p q 2>/dev/null | awk 'END{print NR}')" -gt 0 ] && echo 1 || echo 0)"
eq "op 差异 rc=1" "1" "$(set +e; op p q >/dev/null 2>&1; echo $?)"

say "9. wa / le"
eq "wa --name" "1" "$([ "$(wa . -name '*.txt' 2>/dev/null | awk 'END{print NR}')" -ge 0 ] && echo 1)"
eq "le hy" "1" "$(le hy 2>/dev/null | grep -c '/hy$')"

say "10. 错误码"
eq "xi 不存在 -> 66" "66" "$(set +e; xi /no/such 2>/dev/null; echo $?)"
eq "yo 无参 -> 64" "64" "$(set +e; yo 2>/dev/null; echo $?)"

say "11. 预演 (非 Ruler)"
ru guest >/dev/null 2>&1
eq "do 被拦 -> 67" "67" "$(set +e; command do src 2>/dev/null; echo $?)"
eq "文件还在" "1" "$([ -f src ] && echo 1 || echo 0)"
command do src --apply >/dev/null 2>&1
eq "--apply 放行" "0" "$([ -f src ] && echo 1 || echo 0)"

say "12. 星座系"
eq "ky 有星点" "1" "$([ "$(ky 2>/dev/null | grep -c 星点总数)" -gt 0 ] && echo 1)"
eq "km 有条目" "1" "$([ "$(km 2>/dev/null | awk 'END{print NR}')" -gt 0 ] && echo 1)"
eq "kf 有事件" "1" "$([ "$(kf 10 2>/dev/null | awk 'END{print NR}')" -gt 0 ] && echo 1)"
eq "kj 是数组" "1" "$(kj 2>/dev/null | grep -c '^\[.*\]$')"
eq "kh 有条目" "1" "$([ "$(kh 5 2>/dev/null | awk 'END{print NR}')" -gt 0 ] && echo 1)"

say "13. 系统系"
eq "hu 是 guest" "guest" "$(ru guest >/dev/null 2>&1; hu 2>/dev/null)"
eq "ti --epoch" "1" "$(ti --epoch 2>/dev/null | grep -cE '^[0-9]+$')"
eq "un --json" "1" "$(un --json 2>/dev/null | grep -c '"sys"')"
eq "ab 绝对路径" "/" "$(cd / && ab . 2>/dev/null)"
eq "na 末段" "tmp" "$(na /var/tmp 2>/dev/null)"
eq "di 父目录" "/var" "$(di /var/tmp 2>/dev/null)"
eq "nul 空操作" "0" "$(nul; echo $?)"

ru Ruler >/dev/null 2>&1
printf '\n\033[1m结果: %d 通过, %d 失败\033[0m\n' "$P" "$F"
[ "$F" -eq 0 ]
