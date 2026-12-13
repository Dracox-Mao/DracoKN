# ============================================================
#  Draco Star — 公共函数库
#  被 bin/* 下的所有命令 source
# ============================================================

# ---------- 路径 ----------
DS_ROOT="${DRACO_ROOT:-/var/minis/workspace/dracostar}"
DS_CONF="$DS_ROOT/etc/dra.conf"

if [ -f "$DS_CONF" ]; then
    . "$DS_CONF"
    REPO="${REPO//@ROOT@/$DS_ROOT}"
    CACHE="${CACHE//@ROOT@/$DS_ROOT}"
    DB="${DB//@ROOT@/$DS_ROOT}"
    LOG="${LOG//@ROOT@/$DS_ROOT}"
    RUTO_SCOPE="${RUTO_SCOPE//@ROOT@/$DS_ROOT}"
fi

# 仓库: 环境变量 > 工程 repo/ > 缺省远端
if [ -z "${REPO:-}" ] && [ -d "$DS_ROOT/repo" ]; then
    REPO="$DS_ROOT/repo"
fi
REPO="${REPO:-https://repo.draco-star.org/stable}"

# 工程模式 (DRACO_ROOT 非 /) 下, 可变数据都落在工程里
if [ "$DS_ROOT" != "/" ]; then
    CACHE="$DS_ROOT/var/cache/dra"
    DB="$DS_ROOT/var/lib/dra/installed.db"
    LOG="$DS_ROOT/var/log/dra.log"
    RUTO_SCOPE="$DS_ROOT/run/dra.ruto"
    DS_FILELIST="$DS_ROOT/var/lib/dra/filelist.db"
    DS_IDENT="$DS_ROOT/run/dra.identity"
else
    CACHE="${CACHE:-/var/cache/dra}"
    DB="${DB:-/var/lib/dra/installed.db}"
    LOG="${LOG:-/var/log/dra.log}"
    RUTO_SCOPE="${RUTO_SCOPE:-/run/dra.ruto}"
    DS_FILELIST="${DS_FILELIST:-/var/lib/dra/filelist.db}"
    DS_IDENT="${DS_IDENT:-/run/dra.identity}"
fi
DS_ROOTDIR="${DS_INSTALL_ROOT:-$DS_ROOT/root}"

mkdir -p "$CACHE" "$(dirname "$DB")" "$(dirname "$LOG")" \
         "$(dirname "$RUTO_SCOPE")" "$(dirname "$DS_FILELIST")" \
         "$(dirname "$DS_IDENT")" "$DS_ROOTDIR"
[ -f "$DB" ] || : > "$DB"
[ -f "$DS_FILELIST" ] || : > "$DS_FILELIST"

# ---------- 日志 ----------
ds_log() {
    printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG" >&2
}

# 简洁输出 (不写日志)
ds_out() { printf '%s\n' "$*"; }

# ---------- 身份 ----------
ds_identity() {
    if [ -f "$DS_IDENT" ]; then cat "$DS_IDENT"; else echo "${USER:-user}"; fi
}

ds_is_ruler() {
    _id="$(ds_identity)"
    [ "$_id" = "Ruler" ] && return 0
    # Royal 是隐藏超级身份, 权限等同 Ruler
    [ "$_id" = "Royal" ] && return 0
    # 允许真实 root (系统部署)
    [ "$DS_ROOT" = "/" ] && [ "$(id -u)" = "0" ] && return 0
    return 1
}

# ruto 票据: 30 秒窗口
ds_has_ticket() {
    [ -f "$RUTO_SCOPE" ] || return 1
    now="$(date +%s)"
    t="$(stat -c %Y "$RUTO_SCOPE" 2>/dev/null || echo 0)"
    [ $((now - t)) -le 30 ]
}

ds_need_ruler() {
    ds_is_ruler && return 0
    ds_has_ticket && return 0
    ds_log "dra: 权限不足 — “$*” 需要 Ruler 权限"
    ds_log "     提权方式: ruto dra $*"
    ds_log "     或先切身份: ru"
    exit 77
}

# ---------- 包索引 ----------
# 已安装: DB 中每行 "name<TAB>version"
ds_installed() { cut -f1 "$DB" 2>/dev/null; }
ds_installed_version() {
    awk -F'\t' -v p="$1" '$1==p{print $2; exit}' "$DB" 2>/dev/null
}
ds_is_installed() { awk -F'\t' -v p="$1" '$1==p{found=1} END{exit !found}' "$DB"; }

# 包元数据读取
ds_meta_get() {
    # $1 = pkg, $2 = key
    meta="$(ds_meta_path "$1")"
    [ -f "$meta" ] || return 1
    sed -n "s/^$2=//p" "$meta" | head -1
}

ds_meta_path() {
    p="$1"
    if [ -f "$CACHE/$p/pkg.info" ]; then
        echo "$CACHE/$p/pkg.info"
    elif [ -f "$REPO/$p/pkg.info" ]; then
        echo "$REPO/$p/pkg.info"
    else
        echo ""
    fi
}

# 仓库是否有该包
ds_repo_has() { [ -f "$REPO/$1/pkg.info" ]; }

# 全部可用包
ds_all_pkgs() {
    for d in "$REPO"/*/; do
        [ -d "$d" ] || continue
        basename "$d"
    done 2>/dev/null | sort
}

# ---------- 依赖拓扑排序 ----------
# 输入: 包名列表(空格分隔) -> 输出按依赖先后排序的包名
ds_topo_sort() {
    tmpd="$DS_ROOT/var/tmp"
    mkdir -p "$tmpd"
    edges="$tmpd/deps.$$"
    : > "$edges"
    # 收集所有相关包 (待装 + 依赖闭包)
    queue="$*"
    seen=""
    while [ -n "$queue" ]; do
        set -- $queue
        p="$1"
        shift
        queue="$*"
        case " $seen " in *" $p "*) continue;; esac
        seen="$seen $p"
        meta="$(ds_meta_path "$p")"
        [ -f "$meta" ] || continue
        deps="$(sed -n 's/^depends=//p' "$meta" | head -1)"
        for d in $(printf '%s' "$deps" | tr ', ' '  '); do
            [ -n "$d" ] || continue
            printf '%s\t%s\n' "$d" "$p" >> "$edges"
            queue="$queue $d"
        done
    done
    # 按依赖链输出: 反复取无未满足依赖的节点
    remaining="$(printf '%s\n' $seen | sort)"
    result=""
    guard=0
    while [ -n "$remaining" ]; do
        guard=$((guard + 1))
        [ "$guard" -lt 500 ] || break
        progressed=""
        for p in $remaining; do
            # 依赖是否都已输出
            ready=1
            deps="$(awk -F'\t' -v p="$p" '$2==p{print $1}' "$edges")"
            for d in $deps; do
                case " $result " in
                    *" $d "*) ;;
                    *) ready=0;;
                esac
            done
            if [ "$ready" = 1 ]; then
                result="$result $p"
                progressed="$p"
                break
            fi
        done
        [ -n "$progressed" ] || break
        remaining="$(printf '%s\n' $remaining | grep -vx "$progressed" || true)"
    done
    rm -f "$edges"
    printf '%s\n' $result
}

# 反向依赖: 谁依赖 pkg (用于 remove)
ds_reverse_deps() {
    target="$1"
    for p in $(ds_installed); do
        [ "$p" = "$target" ] && continue
        deps="$(ds_meta_get "$p" depends)"
        for d in $(printf '%s' "$deps" | tr ', ' '  '); do
            [ "$d" = "$target" ] && echo "$p"
        done
    done
}
