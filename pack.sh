#!/bin/sh
# ============================================================
#  DracoKN - 归档打包脚本
#  把 64 位迁移 + HTML 控制内核成果打包为 tar.gz
#  排除可重建的中间产物 (x64/build, x64/obj)，保留源码、脚本、最终镜像与文档
# ============================================================
set -eu
ROOT="$(cd "$(dirname "$0")" && pwd)"
WORKSPACE="$(cd "$ROOT/.." && pwd)"
OUT="$WORKSPACE/DracoKN-64bit-HTML控制内核-归档.tar.gz"
STAGE="$(mktemp -d)"
NAME="DracoKN-64bit"

echo "==> 暂存源码到 $STAGE/$NAME"
mkdir -p "$STAGE/$NAME"
cd "$ROOT"
for item in kernel boot x64 scripts tools web tests docs dracostar repo logs \
            Makefile README.md PROGRESS.md LICENSE CONTRIBUTING.md \
            SECURITY.md CODE_OF_CONDUCT.md .gitattributes DracoStar-Repo-Goal.md HANDOFF-v1.4.1-to-hy4.md \
            dist pack.sh; do
    [ -e "$item" ] || continue
    if [ "$item" = "x64" ]; then
        mkdir -p "$STAGE/$NAME/x64"
        cp -a x64/. "$STAGE/$NAME/x64/"
        rm -rf "$STAGE/$NAME/x64/build" "$STAGE/$NAME/x64/obj"
    elif [ "$item" = "dist" ]; then
        mkdir -p "$STAGE/$NAME/dist"
        cp -a dist/. "$STAGE/$NAME/dist/"
        rm -rf "$STAGE/$NAME/dist/iso"
    else
        cp -a "$item" "$STAGE/$NAME/"
    fi
done
# 64 位 / HTML 控制内核报告（上传包顶层）
for f in "DracoKN-HTML控制内核-实现报告.md" "DracoKN-HTML控制内核-测试日志.txt" \
         "DracoKN-HTML控制面板-截图.png"; do
    [ -e "$f" ] && cp -a "$f" "$STAGE/$NAME/"
done

echo "==> 暂存内容大小: $(du -sh "$STAGE/$NAME" | cut -f1)"
echo "==> 打包 $OUT"
rm -f "$OUT"
tar -czf "$OUT" -C "$STAGE" "$NAME"
rm -rf "$STAGE"
ls -lh "$OUT"
echo "==> 完成"
