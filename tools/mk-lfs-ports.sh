#!/bin/bash
# mk-lfs-ports.sh —— 从现行 LFS 根树切出 lfs-* 重打包端口的 payload。
#
# 分工原则：
#   * 一块文件只归一个端口，按下面的顺序先到先得（toolchain 先拿 include，base 最后拿剩下的）
#   * 已经被 scratchpkg 数据库认领的文件（/var/lib/scratchpkg/db/* 里的清单）不进任何 lfs-* 端口
#   * /opt 下的应用（firefox / node22 / spark-store）另有端口，不进 lfs-base
#   * 数据目录（var/cache、var/lib/apm、var/log、home、media、mnt、build-extra、usr/ports）一律不进
#
# 用法：
#   C=/path/to/rootfs bash mk-lfs-ports.sh --list            # 只算体积，不落盘
#   C=/path/to/rootfs bash mk-lfs-ports.sh                   # 全部生成（xz 压缩）
#   C=/path/to/rootfs bash mk-lfs-ports.sh --only lfs-base    # 只生成某一个的 payload
set -u
C=${C:?请用 C=/path/to/rootfs 指定根树}
SOURCES=${SOURCES:-$C/var/cache/scratchpkg/sources}
DB=${DB:-$C/var/lib/scratchpkg/db}
PORTS=${PORTS:-$C/usr/ports/local}
cd "$C" || exit 1

LIST_ONLY=0
ONLY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --list) LIST_ONLY=1 ;;
    --only) shift; ONLY=${1:-} ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
  shift
done

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
ASSIGNED=$WORK/assigned.txt
: >"$ASSIGNED"
: >"$WORK/assigned-dirs.txt"

# —— 已经被包管理器认领的文件（相对路径） ——
: >"$WORK/db-owned.txt"
if [ -d "$DB" ]; then
  awk 'FNR>1 && $0 !~ /^[[:space:]]*$/' "$DB"/* 2>/dev/null | sed 's#^/##;s#/$##' | sort -u >"$WORK/db-owned.txt"
fi
echo "包管理器已认领：$(wc -l <"$WORK/db-owned.txt") 条"

EXCL=(proc sys dev run tmp lost+found build-extra media mnt home var/cache var/log var/lib/scratchpkg var/lib/apm var/backups usr/ports
      root etc/shadow etc/shadow- etc/gshadow etc/gshadow- etc/sudoers etc/sudoers.d
      etc/credstore etc/credstore.encrypted etc/ssh etc/ssl/private etc/pki/private)

excluded() {
  local p=$1 e
  for e in "${EXCL[@]}"; do
    case "$p" in "$e"|"$e"/*) return 0 ;; esac
  done
  case "$p" in
    *.bak|*.bak-*|*.bak2-*|*.orig|*.rej) return 0 ;;         # 调试备份不进包
    etc/wpa_supplicant/wpa_supplicant-*.conf) return 0 ;;   # 无线口令不进包
    opt/firefox|opt/firefox/*) return 1 ;;                  # 上游 app，归 lfs-firefox
    opt|opt/*) return 0 ;;                                  # 其余 /opt 应用归各自的端口
  esac
  return 1
}

emit() {  # 展开一组 glob（相对 $C），命中的目录再递归展开成扁平清单
  local pat p
  for pat in "$@"; do
    for p in $pat; do
      [ -e "$p" ] || [ -L "$p" ] || continue
      if [ -d "$p" ] && [ ! -L "$p" ]; then
        find "$p"
      else
        printf '%s\n' "$p"
      fi
    done
  done
}

# 一次 awk 过：丢掉 排除前缀 / db 认领（精确）/ 已被前面端口拿走（前缀）的行
FILTER_AWK='
BEGIN{
  while ((getline l < skipf) > 0) skip[l]=1
  while ((getline l < pref) > 0) pre[++n]=l
}
{
  if ($0 in skip) next
  for (i=1; i<=n; i++) { p=pre[i]; if (length($0)>length(p) && substr($0,1,length(p)+1)==p"/") next }
  print
}'
filter_sets() {
  sort -u "$WORK/db-owned.txt" "$ASSIGNED" 2>/dev/null | awk 'NF' >"$WORK/skip.txt"
  sort -u "$WORK/assigned-dirs.txt" | awk 'NF' >"$WORK/pref.txt"
  awk -v skipf="$WORK/skip.txt" -v pref="$WORK/pref.txt" "$FILTER_AWK" | while IFS= read -r p; do
    excluded "$p" || printf '%s\n' "$p"
  done
}

dirs_of() {  # stdin 路径清单 -> stdout 其中的目录（保持顺序）
  tr '\n' '\0' | xargs -0 -r stat -c '%n\t%F' 2>/dev/null | awk -F'\t' '$2=="directory"{print $1}'
}

build_list() {  # $1=端口名，其余=glob
  local name=$1; shift
  emit "$@" | sort -u | filter_sets >"$WORK/$name.txt"
  cat "$WORK/$name.txt" >>"$ASSIGNED"
  dirs_of <"$WORK/$name.txt" >>"$WORK/assigned-dirs.txt"
  sort -u "$ASSIGNED" -o "$ASSIGNED"
  sort -u "$WORK/assigned-dirs.txt" -o "$WORK/assigned-dirs.txt"
}

# —— 分工（顺序即优先级） ——
build_list lfs-kernel boot lib/modules
build_list lfs-toolchain usr/include usr/lib/gcc usr/libexec/gcc \
  usr/lib64/libstdc++\* usr/lib64/libgcc\* usr/lib64/libgomp\* usr/lib64/libatomic\* \
  usr/lib64/libitm\* usr/lib64/libquadmath\* usr/lib64/libasan\* usr/lib64/libubsan\* \
  usr/lib64/liblsan\* usr/lib64/libtsan\* usr/lib64/libhwasan\* usr/lib64/libcc1\* \
  usr/bin/gcc usr/bin/g++ usr/bin/cpp usr/bin/cc usr/bin/as usr/bin/ld usr/bin/ld.bfd \
  usr/bin/ar usr/bin/ranlib usr/bin/nm usr/bin/objcopy usr/bin/objdump usr/bin/readelf \
  usr/bin/strip usr/bin/strings usr/bin/size usr/bin/addr2line usr/bin/c++filt \
  usr/bin/elfedit usr/bin/gprof usr/bin/gcov\* usr/bin/lto-\*
build_list lfs-python usr/lib/python3.14 usr/include/python3.14 usr/lib64/libpython3\* \
  usr/bin/python3 usr/bin/python3.14 usr/bin/pip\* usr/bin/idle3\* usr/bin/pydoc3\*
build_list lfs-docs usr/share/doc usr/share/info usr/share/man usr/share/locale
build_list lfs-fonts usr/share/fonts usr/share/fontconfig
build_list lfs-wayland usr/lib64/libwayland\* usr/lib64/libxkbcommon\* \
  usr/share/wayland usr/share/wayland-protocols usr/bin/wayland-scanner
build_list lfs-cairo usr/lib64/libcairo\* usr/lib64/libpixman\*
build_list lfs-graphics usr/lib64/dri usr/lib64/libGL\* usr/lib64/libEGL\* usr/lib64/libGLES\* \
  usr/lib64/libOpenGL\* usr/lib64/libgbm\* usr/lib64/libglapi\* usr/lib64/libgallium\* \
  usr/lib64/libdrm\* usr/lib64/libvulkan\*
build_list lfs-gtk3 usr/lib64/libgtk-3\* usr/lib64/libgdk-3\* usr/lib64/libatk\* \
  usr/lib64/libatspi\* usr/libexec/gtk-3.0 usr/share/icons usr/share/mime \
  usr/share/glib-2.0 usr/share/gtk-3.0
build_list lfs-desktop usr/bin/labwc usr/bin/swaybg usr/bin/foot usr/bin/swayimg \
  usr/bin/waybar usr/bin/grim usr/bin/slurp usr/lib64/libwlroots\* usr/lib64/libfcft\* \
  usr/lib64/libtllist\* usr/lib64/libscenefx\* usr/share/labwc usr/share/wayland-sessions \
  usr/share/foot usr/share/swayimg usr/share/waybar usr/share/grim
build_list lfs-firefox opt/firefox usr/local/bin/firefox

# base = 整树 − 上面所有端口 − 排除项
{ find . -mindepth 1 \
    \( -path ./proc -o -path ./sys -o -path ./dev -o -path ./run -o -path ./tmp \
       -o -path ./lost+found -o -path ./build-extra -o -path ./media -o -path ./mnt \
       -o -path ./home -o -path ./var/cache -o -path ./var/log -o -path ./var/lib/scratchpkg \
       -o -path ./var/lib/apm -o -path ./usr/ports -o -path ./opt \) -prune -o \
    -print 2>/dev/null | sed 's#^\./##' | grep -v '^\.$' | sort -u
} | filter_sets >"$WORK/lfs-base.txt"

ver_of() {  # 优先跟端口自己的 version=，没有就用 LFS 版本号
  local f=$PORTS/$1/spkgbuild
  if [ -f "$f" ]; then
    sed -n 's/^version=["]\{0,1\}\([^" ]*\)["]\{0,1\}$/\1/p' "$f" | head -1
  fi
}

# —— 统计 + 生成 ——
for name in lfs-kernel lfs-toolchain lfs-python lfs-docs lfs-fonts lfs-wayland lfs-cairo lfs-graphics lfs-gtk3 lfs-desktop lfs-firefox lfs-base; do
  f=$WORK/$name.txt
  [ -f "$f" ] || continue
  n=$(wc -l <"$f")
  # 清单已是扁平的，直接累加各条目自身的字节数（tar 用 --no-recursion，不会重复）
  t=$(tr '\n' '\0' <"$f" | xargs -0 -r stat -c '%s' 2>/dev/null | awk '{s+=$1} END{print s+0}')
  printf '%-14s 条目 %-6s 未压缩 %s\n' "$name" "$n" "$(numfmt --to=iec --suffix=B "$t")"
  [ "$LIST_ONLY" = 1 ] && continue
  [ -n "$ONLY" ] && [ "$ONLY" != "$name" ] && continue
  [ "$n" -eq 0 ] && { echo "  （空清单，跳过）"; continue; }
  mkdir -p "$SOURCES"
  v=$(ver_of "$name")
  out=$SOURCES/$name-$v.tar.xz
  if XZ_OPT="-1 -T0" tar -C "$C" -c -J --no-recursion --ignore-failed-read -f "$out" --files-from="$f" 2>"$WORK/$name.err"; then
    printf '  -> %s （%s）\n' "$out" "$(numfmt --to=iec --suffix=B "$(stat -c %s "$out")")"
  else
    echo "  !! 失败，见 $WORK/$name.err"
    head -3 "$WORK/$name.err"
  fi
done

echo
echo "剩余空间：$(df -h "$SOURCES" | awk 'NR==2{print $4}')"
