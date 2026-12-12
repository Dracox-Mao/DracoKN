#!/bin/sh
# ============================================================
#  Draco Star — 工具公共前端
#    ds_init <tool>        初始化路径/星座记录
#    ds_emit <verb> <obj>  写一条星历
#    ds_die  <code> <msg>  以错误码退出
#    ds_guard <desc> [--apply]
# ============================================================

DS_TOOL="${DS_TOOL:-unknown}"
DS_ROOT="${DRACO_ROOT:-/var/minis/workspace/dracostar}"
export DRACO_ROOT="$DS_ROOT"

if [ "$DS_ROOT" != "/" ]; then
    DS_CONSTELLA="$DS_ROOT/var/log/constellation.log"
    DS_IDENT="$DS_ROOT/run/dra.identity"
    DS_FILELIST="$DS_ROOT/var/lib/dra/filelist.db"
    DS_INSTALLED="$DS_ROOT/var/lib/dra/installed.db"
    DS_ROOTDIR="$DS_ROOT/root"
else
    DS_CONSTELLA="/var/log/constellation.log"
    DS_IDENT="/run/dra.identity"
    DS_FILELIST="/var/lib/dra/filelist.db"
    DS_INSTALLED="/var/lib/dra/installed.db"
    DS_ROOTDIR="/"
fi

ds_init() {
    DS_TOOL="$1"
    mkdir -p "$(dirname "$DS_CONSTELLA")" "$(dirname "$DS_IDENT")" \
             "$(dirname "$DS_FILELIST")" "$DS_ROOTDIR"
}

ds_emit() {
    verb="$1"; obj="${2:-}"; rc="${3:-0}"
    printf '◇ %s %s\n' "$verb" "$obj" >&2
    printf '%s\t%s\t%s\t%s\t%s\n' "$(date +%s)" "$DS_TOOL" "$verb" "$obj" "$rc" \
        >> "$DS_CONSTELLA" 2>/dev/null || true
}

ds_die() {
    code="$1"; shift
    printf '%s: %s\n' "$DS_TOOL" "$*" >&2
    exit "$code"
}

ds_identity() {
    if [ -f "$DS_IDENT" ]; then cat "$DS_IDENT"; else echo "${USER:-user}"; fi
}
ds_is_ruler() { [ "$(ds_identity)" = "Ruler" ]; }

ds_json_escape() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

ds_guard() {
    desc="$1"; apply="${2:-}"
    if ds_is_ruler || [ "$apply" = "--apply" ]; then return 0; fi
    printf '◇ 预演 · %s\n' "$desc" >&2
    printf '  当前身份 %s 缺少 Ruler 权限\n' "$(ds_identity)" >&2
    printf '  提权: ruto %s %s\n' "$DS_TOOL" "$*" >&2
    printf '  或在命令末加 --apply 强制\n' >&2
    exit 67
}
