#!/bin/sh
# ============================================================
#  Draco Star — 端到端测试
#  用法: sh tests/e2e.sh
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DRACO_ROOT="$ROOT"
export PATH="$ROOT/bin:$PATH"

PASS=0
FAIL=0
# 本地 wc 被 Draco 的 wc 命令覆盖, 用 awk 计数
awkC(){ awk 'END{print NR}'; }

ok()   { PASS=$((PASS + 1)); printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { # check <desc> <expected> <actual>
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (期望 [$2] 实际 [$3])"; fi
}

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }

# 干净起点
rm -rf "$ROOT/var" "$ROOT/run"
rm -f "$ROOT/root" 2>/dev/null || true
rm -rf "$ROOT/root"

say "1. 基础信息"
check "dra version" "Draco Star (dra) 2.0.0" "$(dra version | head -1)"

say "2. 仓库与查询"
dra pull >/dev/null 2>&1
check "search editor 命中" "1" "$(dra search editor | grep -c hello-editor)"
check "list --all 4 个包" "4" "$(dra list --all | tail -n +2 | awkC)"
check "count 已安装 0" "0" "$(dra count | grep '已安装' | awk -F: '{gsub(/ /,"",$2); print $2}')"

say "3. 权限: 普通身份被拒绝"
set +e
out="$(dra install hello-editor 2>&1)"; rc=$?
set -e
check "普通身份 install 退出码 77" "77" "$rc"

say "4. ruto 单次提权"
ruto dra install hello-editor >/dev/null 2>&1
check "hello-editor 已安装" "1" "$(dra list | grep -c hello-editor)"
# 上一条命令结束后票据应已销毁
check "票据已回收" "0" "$(ls "$ROOT/run/dra.ruto" 2>/dev/null | awkC)"

say "5. 依赖自动安装 + 拓扑"
ruto dra install dracokn-tools >/dev/null 2>&1
check "fastfetch 被自动带上" "1" "$(dra list | grep -c fastfetch)"
check "deps-tree 两行" "2" "$(dra deps-tree dracokn-tools | awkC)"
check "whatdepends 反向依赖" "dracokn-tools" "$(dra whatdepends fastfetch)"

say "6. 文件清单 / owner"
check "files hello-editor" "/bin/hello-editor" "$(dra files hello-editor)"
check "owner 反查" "/bin/fastfetch -> fastfetch" "$(dra owner bin/fastfetch)"
check "文件真实落盘" "1" "$( [ -f "$ROOT/root/bin/fastfetch" ] && echo 1 || echo 0 )"

say "7. 完整性 check / fix"
dra check >/dev/null 2>&1
rm -f "$ROOT/root/bin/fastfetch"
dra check >/dev/null 2>&1 || true
check "缺文件被检出" "1" "$(dra check 2>&1 | grep -c '个缺失')"
ruto dra fix >/dev/null 2>&1 || true
check "fix 后文件恢复" "1" "$( [ -f "$ROOT/root/bin/fastfetch" ] && echo 1 || echo 0 )"

check "why 记录依赖者" "dracokn-tools" "$(dra why fastfetch | sed -n '2s/ *//p')"

say "8. 卸载保护"
set +e
ruto dra remove fastfetch >/dev/null 2>&1; rc=$?
set -e
check "被依赖时拒绝卸载 (rc=1)" "1" "$rc"
ruto dra remove --force fastfetch >/dev/null 2>&1
check "强制卸载成功" "0" "$(dra list | grep -c fastfetch || true)"

say "9. 升级"
ruto dra install star-shell >/dev/null 2>&1
sed -i 's/^version=.*/version=2.1.0/' "$ROOT/repo/star-shell/pkg.info"
check "dry-run 检出可升级" "1" "$(ruto dra upgrade --dry-run | grep -c star-shell)"
ruto dra upgrade >/dev/null 2>&1
check "升级后版本 2.1.0" "2.1.0" "$(dra list | awk '/star-shell/{print $2}')"
sed -i 's/^version=.*/version=2.0.0/' "$ROOT/repo/star-shell/pkg.info"

say "10. 包体 sha256 校验"
ruto dra pull hello-editor >/dev/null 2>&1
set +e
out="$(ruto dra verify hello-editor 2>&1)"; rc=$?
set -e
check "verify 通过" "0" "$rc"
printf 'tamper' >> "$ROOT/var/cache/dra/hello-editor/hello-editor.pkg.tar"
set +e
ruto dra verify hello-editor >/dev/null 2>&1; rc=$?
set -e
check "篡改被检出 (rc=1)" "1" "$rc"
cp "$ROOT/repo/hello-editor/hello-editor.pkg.tar" \
   "$ROOT/var/cache/dra/hello-editor/"

say "11. 本地包安装"
mkdir -p /tmp/ds-local.$$
printf 'name=demo-local\nversion=0.1.0\narch=i386\ndescription=本地演示\nfiles=bin/demo-local\n' \
    > /tmp/ds-local.$$/pkg.info
( cd /tmp/ds-local.$$ && tar -cf demo-local.pkg.tar pkg.info )
ruto dra install-local /tmp/ds-local.$$/demo-local.pkg.tar >/dev/null 2>&1
check "demo-local 已安装" "1" "$(dra list | grep -c demo-local)"
rm -rf /tmp/ds-local.$$

say "12. 缓存与同步"
ruto dra clean >/dev/null 2>&1
check "clean 后缓存空" "0" "$(ls -1 "$ROOT/var/cache/dra" 2>/dev/null | awkC)"
ruto dra sync >/dev/null 2>&1
check "sync 后重新拉取" "1" "$( [ -f "$ROOT/var/cache/dra/hello-editor/pkg.info" ] && echo 1 || echo 0 )"

say "13. 账本"
check "history 有条目" "1" "$( [ "$(dra history | awkC)" -gt 0 ] && echo 1 )"
check "why (卸载后) 报告未安装" "1" "$(dra why fastfetch 2>/dev/null | grep -c 未安装 || true)"

printf '\n\033[1m结果: %d 通过, %d 失败\033[0m\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
