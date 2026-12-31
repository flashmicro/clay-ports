#!/bin/bash
# verify-lfs-payloads.sh —— 抽查每个 lfs-* payload：条目数、抽样 sha256、越界路径
set -u
C=${C:?请用 C=/path/to/rootfs 指定根树}
SOURCES=${SOURCES:-$C/var/cache/scratchpkg/sources}
bad=0
for t in "$SOURCES"/lfs-*.tar.xz; do
  n=$(basename "$t" .tar.xz)
  cnt=$(tar -tf "$t" 2>/dev/null | wc -l)
  abs=$(tar -tf "$t" 2>/dev/null | grep -c '^/')
  samp=$(tar -tf "$t" | awk 'NR%997==1' | head -4)
  mism=0
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    [ -f "$C/$f" ] && [ ! -L "$C/$f" ] || continue
    a=$(tar -xOf "$t" "$f" 2>/dev/null | sha256sum | cut -d' ' -f1)
    b=$(sha256sum "$C/$f" | cut -d' ' -f1)
    [ "$a" = "$b" ] || { mism=$((mism+1)); echo "   抽样不一致: $f"; }
  done <<<"$samp"
  printf '%-12s 条目 %-6s 越界 %-3s 抽样不一致 %-3s %s\n' "$n" "$cnt" "$abs" "$mism" "$([ "$abs" -eq 0 ] && [ "$mism" -eq 0 ] && echo OK || echo 检查)"
  [ "$abs" -ne 0 ] && bad=1
  [ "$mism" -ne 0 ] && bad=1
done
exit $bad
