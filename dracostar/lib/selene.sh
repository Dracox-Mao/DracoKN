#!/bin/sh
# ============================================================
#  Draco Star — 基础前端 (star.sh 的轻量版)
#    ds_init <tool>
#    ds_emit <verb> <object> [rc]
#    ds_die  <code> <msg>
#    ds_guard <desc> [--apply]
#    ds_is_ruler / ds_identity
#    ds_join <格式> args...
# ============================================================

DS_TOOL="${DS_TOOL:-unknown}"
DS_ROOT="${DRACO_ROOT:-/var/minis/workspace/dracostar}"
export DRACO_ROOT="$DS_ROOT"

if [ "$DS_ROOT" != "/" ]; then
    DS_CONSTELLA="$DS_ROOT/var/log/constellation.log"
    DS_IDENT="$DS_ROOT/run/dra.identity"
else
    DS_CONSTELLA="/var/log/constellation.log"
    DS_IDENT="/run/dra.identity"
fi

ds_init() {
    DS_TOOL="$1"
    mkdir -p "$(dirname "$DS_CONSTELLA")" "$(dirname "$DS_IDENT")"
    : >> "$DS_CONSTELLA" 2>/dev/null || true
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

ds_guard() {
    desc="$1"; apply="${2:-}"
    if ds_is_ruler || [ "$apply" = "--apply" ]; then return 0; fi
    printf '◇ 预演 · %s\n' "$desc" >&2
    printf '  身份 %s 缺少 Ruler 权限\n' "$(ds_identity)" >&2
    printf '  提权: ruto %s <args>\n' "$DS_TOOL" >&2
    printf '  或尾部加 --apply 强制\n' >&2
    exit 67
}

# 拼接所有参数(保留空格)
ds_join() {
    out=""; first=1
    for a in "$@"; do
        if [ "$first" = 1 ]; then out="$a"; first=0
        else out="$out $a"; fi
    done
    printf '%s' "$out"
}
