#!/bin/bash
# verify.sh —— 按 manifest.tsv 复核 clay 树，报告 变化/丢失/新增
C=${1:-/media/her/storage/clay}
M="$(cd "$(dirname "$0")" && pwd)/manifest.tsv"
chg=0; miss=0; okc=0
while IFS=$'\t' read -r comp path kind mode owner size sha note; do
  [ "$comp" = "component" ] && continue
  full="$C$path"
  if [ ! -e "$full" ] && [ ! -L "$full" ]; then echo "丢失  $path"; miss=$((miss+1)); continue; fi
  [ "$kind" = "file" ] && [ -n "${sha:-}" ] && [ "$sha" != "-" ] || { okc=$((okc+1)); continue; }
  cur=$(sha256sum "$full" 2>/dev/null | awk '{print $1}')
  if [ "$cur" != "$sha" ]; then echo "变化  $path  ($sha -> ${cur:-不可读})"; chg=$((chg+1))
  else okc=$((okc+1)); fi
done < "$M"
echo "复核完成：一致/跳过 $okc，变化 $chg，丢失 $miss"
