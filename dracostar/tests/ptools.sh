#!/bin/sh
# ============================================================
#  Draco Star 用户态工具链测试
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DRACO_ROOT="$ROOT"
export PATH="$ROOT/bin:$PATH"

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
eq()  { [ "$2" = "$3" ] && ok "$1" || bad "$1 (期望[$2] 实际[$3])"; }
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
cd "$T"

# 确保是 Ruler 身份, 方便测试写操作
ru Ruler >/dev/null 2>&1 || true

say "1. draco-echo / draco-printf"
eq "echo 输出" "hello" "$(draco-echo hello 2>/dev/null)"
eq "echo --json" '{"text":"a b","len":3}' "$(draco-echo --json 'a b' 2>/dev/null)"
eq "printf %s" "abc" "$(draco-printf 'abc' 2>/dev/null | tr -d '\n')"

say "2. draco-touch / draco-mkdir / draco-ls"
draco-touch f1 >/dev/null 2>&1
draco-mkdir d1/d2 >/dev/null 2>&1
eq "touch 建文件" "1" "$([ -f f1 ] && echo 1 || echo 0)"
eq "mkdir -p" "1" "$([ -d d1/d2 ] && echo 1 || echo 0)"
eq "ls 含 f1" "1" "$(draco-ls 2>/dev/null | grep -c f1)"

say "3. draco-cp / draco-mv / draco-rm"
draco-echo hello > src.txt 2>/dev/null
draco-cp src.txt dst.txt >/dev/null 2>&1
eq "cp 成功" "1" "$([ -f dst.txt ] && echo 1 || echo 0)"
draco-mv dst.txt moved.txt >/dev/null 2>&1
eq "mv 成功" "1" "$([ -f moved.txt ] && echo 1 || echo 0)"
draco-rm moved.txt >/dev/null 2>&1
eq "rm 成功" "0" "$([ -f moved.txt ] && echo 1 || echo 0)"

say "4. draco-cat / draco-head / draco-tail / draco-wc"
printf 'l1\nl2\nl3\nl4\nl5\n' > lines.txt
eq "cat 行数" "5" "$(draco-cat lines.txt 2>/dev/null | wc -l)"
eq "head -n 2" "2" "$(draco-head -n 2 lines.txt 2>/dev/null | wc -l)"
eq "tail -n 2" "2" "$(draco-tail -n 2 lines.txt 2>/dev/null | wc -l)"
eq "wc 行" "5" "$(draco-wc lines.txt 2>/dev/null | awk '{print $1}')"

say "5. draco-grep (含 --json)"
eq "grep 命中" "1" "$(draco-grep l3 lines.txt 2>/dev/null | wc -l)"
eq "grep -i" "1" "$(draco-grep -i L3 lines.txt 2>/dev/null | wc -l)"
r=$(set +e; draco-grep zzz lines.txt >/dev/null 2>&1; echo $?)
eq "grep 未命中返回非 0" "1" "$([ "$r" != 0 ] && echo 1 || echo 0)"
eq "grep --json 结构" '1' "$(draco-grep --json l2 lines.txt 2>/dev/null | grep -c '"line":2')"

say "6. draco-sort / draco-unique / draco-cut / draco-tr"
printf 'b\na\nc\n' > s.txt
eq "sort 首个" "a" "$(draco-sort s.txt 2>/dev/null | head -1)"
printf 'x\nx\ny\n' > u.txt
eq "unique 行数" "2" "$(draco-unique u.txt 2>/dev/null | wc -l)"
printf 'a:b:c\n' > c.txt
eq "cut 第2列" "b" "$(draco-cut -f 2 -d : c.txt 2>/dev/null)"
eq "tr 替换" "ABC" "$(echo abc | draco-tr abc ABC 2>/dev/null)"

say "7. draco-diff / draco-cmp"
printf 'a\n' > p.txt; printf 'b\n' > q.txt
eq "diff 有差异" "1" "$( [ "$(draco-diff p.txt q.txt 2>/dev/null | wc -l)" -gt 0 ] && echo 1)"
eq "cmp 差异 rc=1" "1" "$(set +e; draco-cmp p.txt q.txt >/dev/null 2>&1; echo $?)"

say "8. draco-find / draco-which"
eq "find .txt 有结果" "7" "$(draco-find . -name '*.txt' 2>/dev/null | wc -l)"
eq "which draco-ls" "1" "$(draco-which draco-ls 2>/dev/null | grep -c draco-ls)"

say "9. 错误码空间"
eq "draco-cat 不存在 -> 66" "66" "$(set +e; draco-cat /no/such 2>/dev/null; echo $?)"
eq "draco-mkdir 无参 -> 64" "64" "$(set +e; draco-mkdir 2>/dev/null; echo $?)"

say "10. 预演模式 (非 Ruler 下写操作被拦截)"
ru guest >/dev/null 2>&1
eq "guest 删文件被拦 -> 67" "67" "$(set +e; draco-rm src.txt 2>/dev/null; echo $?)"
eq "文件还在" "1" "$([ -f src.txt ] && echo 1 || echo 0)"
draco-rm src.txt --apply >/dev/null 2>&1
eq "--apply 放行" "0" "$([ -f src.txt ] && echo 1 || echo 0)"

say "11. 星座记录 (star)"
eq "star 有星点" "1" "$( [ "$(star 2>/dev/null | grep -c 星点总数)" -gt 0 ] && echo 1)"
eq "star --json 是数组" "1" "$(star --json 2>/dev/null | grep -c '^\[.*\]$')"
eq "star --map 有工具" "1" "$( [ "$(star --map 2>/dev/null | grep -c draco-)" -gt 0 ] && echo 1 || echo 0 )"
eq "star-history 有条目" "1" "$( [ "$(star-history 5 2>/dev/null | grep -c draco-)" -gt 0 ] && echo 1 || echo 0 )"

say "12. draco-id / draco-whoami / draco-date / draco-uname"
eq "whoami 是 guest" "guest" "$(draco-whoami 2>/dev/null)"
eq "id --json 有 ruler" "1" "$(draco-id --json 2>/dev/null | grep -c '"ruler":false')"
eq "date --epoch 是数字" "1" "$(draco-date --epoch 2>/dev/null | grep -cE '^[0-9]+$')"
eq "uname --json" "1" "$(draco-uname --json 2>/dev/null | grep -c '"sys"')"

ru Ruler >/dev/null 2>&1
printf '\n\033[1m结果: %d 通过, %d 失败\033[0m\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
