#!/bin/bash
# gen-manifest.sh —— 为 clay 树里「手工落盘、没进 scratchpkg」的组件生成账本
# 用法（宿主侧）：bash gen-manifest.sh [clay_root]
# 产出：manifest.tsv（逐文件 sha256）、summary.md（按组件的统计）、verify.sh（校验脚本）
C=${1:-/media/her/storage/clay}
OUT=$(cd "$(dirname "$0")" && pwd)
TS=$(date +%Y%m%d-%H%M%S)
TSV="$OUT/manifest.tsv"
HASH_MAX=$((32*1024*1024))   # 超过 32MB 只记体积不比 sha256（大文件另算，见 summary）

echo -e "component\tpath\tkind\tmode\towner\tsize\tsha256\tnote" > "$TSV"

emit_file() {  # $1=component  $2=abs path in clay
  local comp="$1" p="$2" full="$C$2"
  local kind="" mode="" own="" sz=0 sha="-" note="-"
  if [ -L "$full" ]; then
    kind=link; mode=$(stat -c%a "$full" 2>/dev/null); own=$(stat -c '%U:%G' "$full" 2>/dev/null)
    sz=0; sha="-"; note="->$(readlink "$full" 2>/dev/null)"
  elif [ -d "$full" ]; then
    kind=dir; mode=$(stat -c%a "$full" 2>/dev/null); own=$(stat -c '%U:%G' "$full" 2>/dev/null)
    sz=$(du -sb "$full" 2>/dev/null | awk '{print $1}'); sha="-"; note="tree"
  elif [ -f "$full" ]; then
    kind=file; mode=$(stat -c%a "$full" 2>/dev/null); own=$(stat -c '%U:%G' "$full" 2>/dev/null)
    sz=$(stat -c%s "$full" 2>/dev/null)
    if [ -r "$full" ]; then
      [ "${sz:-0}" -le "$HASH_MAX" ] && sha=$(sha256sum "$full" 2>/dev/null | awk '{print $1}')
    else
      note="不可读(宿主无权限)"
    fi
  else
    echo -e "$comp\t$p\tmissing\t-\t-\t-\t-\t-" >> "$TSV"; return
  fi
  echo -e "$comp\t$p\t$kind\t$mode\t$own\t$sz\t$sha\t$note" >> "$TSV"
}

# 组件定义：名称|说明|路径(空格分隔，支持通配)
while IFS='|' read -r comp desc paths; do
  [ -z "${comp:-}" ] && continue
  for pat in $paths; do
    for f in $C$pat; do
      { [ -e "$f" ] || [ -L "$f" ]; } || continue
      emit_file "$comp" "${f#$C}"
    done
  done
done <<'TABLE'
nss-nspr|NSS 3.126 + NSPR 4.40（修 Electron 白屏，旧 3.110 备份在 build-extra/nss-backup-3.110）|/usr/lib64/libnspr4.so /usr/lib64/libplc4.so /usr/lib64/libplds4.so /usr/lib64/libnss3.so /usr/lib64/libnssutil3.so /usr/lib64/libsmime3.so /usr/lib64/libssl3.so /usr/lib64/libsoftokn3.so /usr/lib64/libfreebl3.so /usr/lib64/libfreeblpriv3.so /usr/lib64/libnssckbi.so /usr/lib64/libnssdbm3.so /usr/lib64/libnsssysinit.so
cups|CUPS 2.4.19 的 libcups.so.2（Electron NEEDED）|/usr/lib64/libcups.so* /usr/lib64/libcupsimage.so*
tools|aria2 薄壳 / curl / zenity / libnotify / desktop-file-utils / bubblewrap / fuse3 / unzip 兼容层 / xdg-utils 兼容层|/usr/bin/aria2c /usr/bin/curl /usr/bin/zenity /usr/bin/notify-send /usr/bin/desktop-file-validate /usr/bin/bwrap /usr/bin/fusermount3 /usr/bin/unzip /usr/bin/xdg-open /usr/bin/xdg-mime /usr/bin/xdg-settings
node22|Node 22 预编译运行时（商店构建用）|/opt/node22
spark-store|星火商店 5.4.0 本体 800M|/opt/spark-store /usr/bin/spark-store /usr/share/applications/spark-store.desktop /usr/share/polkit-1/actions/*spark*
apm|APM 运行时与已装应用（APM 自己登记在 /var/lib/apm）|/var/lib/apm /usr/bin/pkexec /usr/bin/apm* /opt/apm /usr/share/apm
doas|doas-lite（自编 setuid 提权，无口令）|/usr/bin/doas /etc/doas.conf /usr/local/src/doas-lite.c
seat|seatd 服务与运行期目录（普通用户跑桌面的授权链）|/etc/systemd/system/seatd.service /etc/systemd/system/multi-user.target.wants/seatd.service /etc/systemd/system/multi-user.target.wants/wifi-autoconnect.service /etc/tmpfiles.d/clay-runtime.conf
wifi|无线自连：服务 + drop-in + 保存的配置|/usr/lib/systemd/system/wifi-autoconnect.service /etc/systemd/system/wifi-autoconnect.service.d/override.conf /etc/wpa_supplicant/wpa_supplicant-wlp2s0.conf /etc/wpa_supplicant/wpa_supplicant-wlan0.conf /etc/systemd/network/25-wlan.network
jpeg8|JPEG 8 ABI（本机 WPS 借来的 libjpeg.so.8，给 bennu-decoder）|/usr/lib64/libjpeg.so.8 /usr/lib64/libjpeg.so.8.0.2 /usr/lib/libjpeg.so.8
clay-scripts|clay 侧全部自写脚本（桌面/截图/网络/取证）|/usr/local/bin/clay-desktop /usr/local/bin/clay-session /usr/local/bin/clay-fix-bookmarks /usr/local/bin/netdiag /usr/local/bin/viewer-selftest /usr/local/bin/picview /usr/local/bin/fm /usr/local/bin/shot /usr/local/bin/wifi /usr/local/bin/wifi-boot /usr/local/bin/spark-store-user /usr/local/bin/spark-store-diag /usr/local/bin/store-evidence /usr/local/bin/store-install-probe /usr/local/bin/xdg-open /usr/local/bin/clayedit /usr/local/bin/firefox /usr/local/bin/verify-input /usr/local/bin/itstool /usr/local/bin/wifi-setup /usr/local/bin/flickos-session /usr/local/bin/swayimg
skel|家目录骨架（书签/XDG 目录的唯一来源）|/etc/skel /etc/skel/.bashrc /etc/skel/.bash_profile /etc/skel/.config /etc/skel/.config/user-dirs.dirs /etc/skel/.config/gtk-3.0
mime|MIME 关联与桌面入口|/usr/share/applications/mimeapps.list /usr/share/applications/swayimg.desktop /usr/share/applications/htypaint.desktop /usr/share/applications/minesweep.desktop
identity|账号与组（clay 1001 / seat 992）|/etc/passwd /etc/group
certs|CA 证书软链（aria2/curl 下载用）|/etc/ssl/cert.pem /etc/ssl/certs/ca-certificates.crt
TABLE

# —— 汇总 ——
SUM="$OUT/summary.md"
{
  echo "# clay 未打包组件账本 —— 汇总（$TS）"
  echo
  echo "根树：\`$C\`；逐文件明细见 \`manifest.tsv\`；校验用 \`verify.sh\`。"
  echo
  echo "| 组件 | 条目数 | 合计体积 | 缺失项 |"
  echo "|---|---|---|---|"
  awk -F'\t' 'NR>1 && $3!="missing"{n[$1]++; s[$1]+=$6} $3=="missing"{m[$1]++} END{for(k in n) printf "%s\t%d\t%d\t%d\n", k, n[k], s[k], m[k]}' "$TSV" |
  while IFS=$'\t' read -r k n s m; do
    printf '| %s | %s | %s | %s |\n' "$k" "$n" "$(numfmt --to=iec --suffix=B "${s:-0}" 2>/dev/null || echo ${s:-0})" "${m:-0}"
  done
  echo
  echo "## 大于 32MB 未做 sha256 的条目"
  echo
  awk -F'\t' 'NR>1 && $3=="file" && $6>33554432{printf "- `%s` %s bytes\n", $2, $6}' "$TSV"
} > "$SUM"

# —— 校验脚本 ——
cat > "$OUT/verify.sh" <<'VEOF'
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
VEOF
chmod 755 "$OUT/verify.sh"

echo "生成完成：$TSV"
echo "汇总：$SUM"
wc -l < "$TSV" | xargs -I{} echo "清单条目：{} 行"
