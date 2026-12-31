#!/bin/bash
# audit-unowned.sh —— 列出根树里「不属于任何已装包、也不属于任何 lfs-* payload」的文件
# 口径和 mk-lfs-ports.sh 的 lfs-base 完全一致，所以输出就是 lfs-base 会吞下的东西。
set -u
C=${C:?请用 C=/path/to/rootfs 指定根树}
SOURCES=${SOURCES:-$C/var/cache/scratchpkg/sources}
DB=${DB:-$C/var/lib/scratchpkg/db}
cd "$C" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT

own=$W/own.txt
{ awk 'FNR>1 && NF' "$DB"/* 2>/dev/null; } | sed 's#^/##;s#/$##' | sort -u >"$own"
for t in "$SOURCES"/*.tar "$SOURCES"/*.tar.xz; do
  [ -f "$t" ] || continue
  tar -tf "$t" 2>/dev/null | sed 's#/$##'
done | sort -u >>"$own"
sort -u "$own" -o "$own"

find . -mindepth 1 \
  \( -path ./proc -o -path ./sys -o -path ./dev -o -path ./run -o -path ./tmp \
     -o -path ./lost+found -o -path ./build-extra -o -path ./media -o -path ./mnt \
     -o -path ./home -o -path ./var/cache -o -path ./var/log -o -path ./var/lib/scratchpkg \
     -o -path ./var/lib/apm -o -path ./var/backups -o -path ./usr/ports -o -path ./root \
     -o -path ./opt/node22 -o -path ./opt/spark-store \) -prune -o \
  -print 2>/dev/null | sed 's#^\./##' | grep -v '^\.$' | sort -u |
awk -v ownf="$own" '
  BEGIN{ while ((getline l < ownf) > 0) have[l]=1 }
  {
    p=$0
    # 祖先已归包则跳过（目录整体属于某个包）
    n=split(p, a, "/"); cur=""
    for (i=1;i<n;i++){ cur = (i==1)?a[1]:cur"/"a[i]; if (cur in have) next }
    if (p in have) next
    print
  }' >"$W/un.txt"

echo "未归包条目：$(wc -l <"$W/un.txt")"
echo
echo "按二级目录汇总（体积倒序）："
: >"$W/agg.raw"
while IFS= read -r p; do
  k=$(printf '%s' "$p" | awk -F/ '{if (NF>=2) print $1"/"$2; else print $1}')
  s=$(stat -c %s "$C/$p" 2>/dev/null || echo 0)
  printf '%s\t%s\t%s\n' "$k" "$s" "$p"
done <"$W/un.txt" >"$W/agg.raw"
awk -F'\t' '{n[$1]++; b[$1]+=$2} END{for (k in n) printf "%12d  %6d 条  %s\n", b[k], n[k], k}' "$W/agg.raw" | sort -rn | head -30 | numfmt --field=1 --to=iec --suffix=B --padding=12
echo
echo "体积最大的 15 个单文件："
sort -t$'\t' -k2 -rn "$W/agg.raw" | head -15 | awk -F'\t' '{printf "%s\t%s\n", $3, $2}' | while IFS=$'\t' read -r p s; do printf '%10s  %s\n' "$(numfmt --to=iec --suffix=B "$s")" "$p"; done
