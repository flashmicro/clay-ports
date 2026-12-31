#!/bin/bash
# mk-ports.sh —— 把「手工落盘、不在 scratchpkg 里」的组件写成 spkgbuild 重打包端口，
# 并从现行根树切出 payload（tar），放进 /var/cache/scratchpkg/sources/。
#
# 套路对齐现有 lfs-* 重打包端口：
#   source=""、nostrip=".*"、PAYLOAD=/var/cache/scratchpkg/sources/<name>-<ver>.tar
#   build() { tar -C "$PKG" -xpf "$PAYLOAD" --no-same-owner }
#
# 用法（宿主侧）：bash mk-ports.sh            # 只做小体积组件（约 8 MB 的 payload）
#                BIG=1 bash mk-ports.sh       # 连 clay-spark-store / clay-node 一起做（+约 1 GB）
#                bash mk-ports.sh --list      # 只看会生成哪些端口
C=${C:?请用 C=/path/to/rootfs 指定根树}
PORTS=$C/usr/ports/local
SRC=$C/var/cache/scratchpkg/sources
BIG=${BIG:-0}
MAINTAINER=${MAINTAINER:-clay-ports contributors}
HOMEPAGE=${HOMEPAGE:-https://github.com/flashmicro/clay-ports}

mkdir -p "$PORTS" "$SRC" || { echo "无法创建 $PORTS / $SRC" >&2; exit 1; }

mkport() {  # $1=name $2=version $3=desc $4=depends $5=文件列表(空格分隔，相对根树) [$6=release]
  local n="$1" v="$2" d="$3" dep="$4" files="$5" rel="${6:-1}"
  mkdir -p "$PORTS/$n" || return 1
  {
    echo "# description	: $d"
    echo "# maintainer	: $MAINTAINER（重打包：payload 取自现行根树）"
    echo
    echo "description=\"$d\""
    echo "homepage=\"$HOMEPAGE\""
    echo "maintainer=\"$MAINTAINER\""
    echo
    echo "name=$n"
    echo "version=$v"
    echo "release=$rel"
    echo "source=\"\""
    # 这个 pkgbuild 的 nostrip 是按字面匹配（*"$pattern"* 里 * 被引号吃掉），
    # 写 nostrip=".*" 根本匹配不上；真正关 strip 要靠 NO_STRIP（pkgbuild 第 650 行默认 no）。
    echo "nostrip=\".*\""
    echo "NO_STRIP=\"yes\""
    echo
    echo "# 重打包 port：payload 是现行根树里的成品文件清单，由 mk-ports.sh 生成。"
    echo "# 清单（根树内相对路径，去掉开头斜杠）："
    for f in $files; do echo "#   $f"; done
    echo "PAYLOAD=/var/cache/scratchpkg/sources/$n-$v.tar"
    echo
    echo "build() {"
    echo "	[ -f \"\$PAYLOAD\" ] || { echo \"payload 缺失: \$PAYLOAD\" >&2; return 1; }"
    echo "	tar -C \"\$PKG\" -xpf \"\$PAYLOAD\" --no-same-owner || return 1"
    echo "}"
  } > "$PORTS/$n/spkgbuild"
  # 依赖要靠端口目录里的 depends 文件（scratch 的 get_depends 读它），spkgbuild 里的 depends= 变量是死的
  if [ -n "$dep" ]; then printf "%s\n" $dep > "$PORTS/$n/depends"; else rm -f "$PORTS/$n/depends"; fi
  echo "端口写入: usr/ports/local/$n/spkgbuild"
}

mkpayload() {  # $1=name $2=version $3..=文件列表
  local n="$1" v="$2"; shift 2
  local out="$SRC/$n-$v.tar" list=() f
  for f in "$@"; do
    for g in $C/$f; do
      { [ -e "$g" ] || [ -L "$g" ]; } || { echo "  跳过(不存在) /$f"; continue; }
      list+=("${g#$C/}")
    done
  done
  [ ${#list[@]} -gt 0 ] || { echo "  无有效文件，跳过 payload: $n"; return 1; }
  tar -C "$C" -cf "$out" -p --numeric-owner "${list[@]}" || return 1
  echo "   payload: $(du -h "$out" | awk '{print $1}')  ($out)"
}

# —— 小体积组件（默认全做）——
mkport clay-nss 3.126 "NSS 3.126 + NSPR 4.40（修 Electron 37 白屏）" "" \
  "/usr/lib64/libnspr4.so /usr/lib64/libplc4.so /usr/lib64/libplds4.so /usr/lib64/libnss3.so /usr/lib64/libnssutil3.so /usr/lib64/libsmime3.so /usr/lib64/libssl3.so /usr/lib64/libsoftokn3.so /usr/lib64/libfreebl3.so /usr/lib64/libfreeblpriv3.so /usr/lib64/libnssckbi.so /usr/lib64/libnssdbm3.so /usr/lib64/libnsssysinit.so"
mkpayload clay-nss 3.126 \
  usr/lib64/libnspr4.so usr/lib64/libplc4.so usr/lib64/libplds4.so usr/lib64/libnss3.so \
  usr/lib64/libnssutil3.so usr/lib64/libsmime3.so usr/lib64/libssl3.so usr/lib64/libsoftokn3.so \
  usr/lib64/libfreebl3.so usr/lib64/libfreeblpriv3.so usr/lib64/libnssckbi.so usr/lib64/libnssdbm3.so \
  usr/lib64/libnsssysinit.so

mkport clay-cups 2.4.19 "CUPS 2.4.19 的 libcups（Electron NEEDED）" "" \
  "/usr/lib64/libcups.so /usr/lib64/libcups.so.2 /usr/lib64/libcupsimage.so /usr/lib64/libcupsimage.so.2"
mkpayload clay-cups 2.4.19 usr/lib64/libcups.so usr/lib64/libcups.so.2 usr/lib64/libcupsimage.so usr/lib64/libcupsimage.so.2

mkport clay-tools 2026.12.31 "商店/桌面所需命令行工具：aria2 薄壳、curl、zenity、libnotify、desktop-file-utils、bubblewrap、fuse3、unzip 兼容层、xdg-utils 兼容层" "" \
  "/usr/bin/aria2c /usr/bin/curl /usr/bin/zenity /usr/bin/notify-send /usr/bin/desktop-file-validate /usr/bin/bwrap /usr/bin/fusermount3 /usr/bin/unzip /usr/bin/xdg-open /usr/bin/xdg-mime /usr/bin/xdg-settings"
mkpayload clay-tools 2026.12.31 \
  usr/bin/aria2c usr/bin/curl usr/bin/zenity usr/bin/notify-send usr/bin/desktop-file-validate \
  usr/bin/bwrap usr/bin/fusermount3 usr/bin/unzip usr/bin/xdg-open usr/bin/xdg-mime usr/bin/xdg-settings

mkport clay-seat 1.0 "seatd 服务与运行期目录（普通用户跑 labwc 的授权链）" "" \
  "/etc/systemd/system/seatd.service /etc/systemd/system/multi-user.target.wants/seatd.service /etc/tmpfiles.d/clay-runtime.conf"
mkpayload clay-seat 1.0 \
  etc/systemd/system/seatd.service etc/systemd/system/multi-user.target.wants/seatd.service \
  etc/tmpfiles.d/clay-runtime.conf

mkport clay-wifi 1.0 "无线开机自连：wifi-autoconnect 服务 + override(wifi-boot,150s) + 25-wlan.network（不含 wpa 口令）" "" \
  "/usr/lib/systemd/system/wifi-autoconnect.service /etc/systemd/system/multi-user.target.wants/wifi-autoconnect.service /etc/systemd/system/wifi-autoconnect.service.d/override.conf /etc/systemd/network/25-wlan.network"
mkpayload clay-wifi 1.0 \
  usr/lib/systemd/system/wifi-autoconnect.service \
  etc/systemd/system/multi-user.target.wants/wifi-autoconnect.service \
  etc/systemd/system/wifi-autoconnect.service.d/override.conf \
  etc/systemd/network/25-wlan.network

mkport clay-jpeg8 1.0 "JPEG 8 ABI libjpeg.so.8（bennu-decoder 需要）" "" \
  "/usr/lib64/libjpeg.so.8 /usr/lib64/libjpeg.so.8.0.2 /usr/lib/libjpeg.so.8"
mkpayload clay-jpeg8 1.0 usr/lib64/libjpeg.so.8 usr/lib64/libjpeg.so.8.0.2 usr/lib/libjpeg.so.8

mkport clay-session 1.0 "clay 桌面/会话/取证脚本与 tty1 直启会话（clay-desktop/clay-session/clay-start/clay-provision + systemd 覆盖）" "" \
  "/usr/local/bin/clay-desktop /usr/local/bin/clay-session /usr/local/bin/clay-fix-bookmarks /usr/local/bin/netdiag /usr/local/bin/viewer-selftest /usr/local/bin/picview /usr/local/bin/fm /usr/local/bin/shot /usr/local/bin/wifi /usr/local/bin/wifi-boot /usr/local/bin/spark-store-user /usr/local/bin/spark-store-diag /usr/local/bin/store-evidence /usr/local/bin/store-install-probe /usr/local/bin/xdg-open /usr/local/bin/clay-start /usr/local/bin/clay-provision /usr/local/bin/clay-session-prep /usr/local/bin/clayedit /usr/local/bin/itstool /usr/local/bin/verify-input /usr/local/bin/wifi-setup /usr/local/bin/flickos-session /usr/local/bin/swayimg /etc/systemd/system/clay-provision.service /etc/systemd/system/multi-user.target.wants/clay-provision.service /etc/systemd/system/clay-session-prep.service /etc/systemd/system/multi-user.target.wants/clay-session-prep.service /etc/systemd/system/getty@tty1.service.d/autologin.conf /etc/systemd/system/getty@tty2.service.d/autologin.conf"           9
mkpayload clay-session 1.0 \
  usr/local/bin/clay-desktop usr/local/bin/clay-session usr/local/bin/clay-fix-bookmarks \
  usr/local/bin/netdiag usr/local/bin/viewer-selftest usr/local/bin/picview usr/local/bin/fm \
  usr/local/bin/shot usr/local/bin/wifi usr/local/bin/wifi-boot usr/local/bin/spark-store-user \
  usr/local/bin/spark-store-diag usr/local/bin/store-evidence usr/local/bin/store-install-probe \
  usr/local/bin/xdg-open usr/local/bin/clay-start usr/local/bin/clay-provision \
  usr/local/bin/clay-session-prep usr/local/bin/clay-power \
  usr/local/bin/clayedit usr/local/bin/itstool usr/local/bin/verify-input \
  usr/local/bin/wifi-setup usr/local/bin/flickos-session usr/local/bin/swayimg \
  etc/systemd/system/clay-provision.service \
  etc/systemd/system/multi-user.target.wants/clay-provision.service \
  etc/systemd/system/clay-session-prep.service \
  etc/systemd/system/multi-user.target.wants/clay-session-prep.service \
  etc/systemd/system/getty@tty1.service.d/autologin.conf \
  etc/systemd/system/getty@tty2.service.d/autologin.conf

mkport clay-skel 1.0 "家目录骨架：/etc/skel（书签与 XDG 目录的唯一来源）" "" \
  "/etc/skel /etc/skel/.bashrc /etc/skel/.bash_profile /etc/skel/.config /etc/skel/.config/user-dirs.dirs /etc/skel/.config/gtk-3.0"
mkpayload clay-skel 1.0 etc/skel

mkport clay-mime 1.0 "系统级 MIME 关联（image/* → swayimg，spk/apt scheme → spark-store）" "" \
  "/usr/share/applications/mimeapps.list"
mkpayload clay-mime 1.0 usr/share/applications/mimeapps.list

mkport clay-apm 1.0 "APM 运行时（应用本体在 /var/lib/apm，属于数据不打包）" "" \
  "/usr/bin/apm /usr/bin/pkexec /usr/libexec/apm /usr/share/apm"
mkpayload clay-apm 1.0 usr/bin/apm usr/bin/pkexec usr/libexec/apm usr/share/apm

# —— doas-lite：真源码端口（源码在树内，打成一个 source tarball）——
STAGE=$(mktemp -d)
mkdir -p "$STAGE/doas-lite-1.0"
cp -a "$C/usr/local/src/doas-lite.c" "$STAGE/doas-lite-1.0/" 2>/dev/null
cp -a "$C/etc/doas.conf" "$STAGE/doas-lite-1.0/" 2>/dev/null
if [ -s "$STAGE/doas-lite-1.0/doas-lite.c" ]; then
  tar -C "$STAGE" -czf "$SRC/doas-lite-1.0.tar.gz" doas-lite-1.0
  cp -f "$SRC/doas-lite-1.0.tar.gz" "$PORTS/doas-lite/"   # pkgbuild 从端口目录找 source
  echo "   源码包: $SRC/doas-lite-1.0.tar.gz"
  mkdir -p "$PORTS/doas-lite"
  cat > "$PORTS/doas-lite/spkgbuild" <<'EOF'
description="doas-lite: minimal doas replacement (setuid, no password prompt, ulimit/libc only)"
homepage="REPLACE_HOMEPAGE"
maintainer="REPLACE_MAINTAINER"

name=doas-lite
version=1.0
release=1
source="doas-lite-1.0.tar.gz"

build() {
	cd doas-lite-1.0
	cc -O2 -o doas doas-lite.c || return 1
	install -Dm4755 doas "$PKG"/usr/bin/doas
	install -Dm644 doas.conf "$PKG"/etc/doas.conf
}
EOF
  sed -i "s|REPLACE_HOMEPAGE|${HOMEPAGE}|; s|REPLACE_MAINTAINER|${MAINTAINER}|" "$PORTS/doas-lite/spkgbuild"
  echo "端口写入: usr/ports/local/doas-lite/spkgbuild"
else
  echo "!! doas 源码缺失，跳过 doas-lite 端口"
fi
rm -rf "$STAGE"

# —— 大体积组件：默认只写端口，payload 由 BIG=1 触发 ——
mkport clay-node 22 "Node 22 预编译运行时（商店构建用）" "" "/opt/node22 /usr/bin/node /usr/bin/npm /usr/bin/npx /usr/bin/corepack"
mkport clay-spark-store 5.4.0 "星火商店 5.4.0 本体（Electron 37）" "clay-node clay-nss clay-cups clay-tools clay-apm clay-jpeg8" \
  "/opt/spark-store /usr/bin/spark-store /usr/share/applications/spark-store.desktop /usr/share/polkit-1/actions/store.spark-app.spark-store.policy /usr/share/polkit-1/actions/store.spark-app.apm-uninstaller.policy"

if [ "$BIG" = "1" ]; then
  echo "== 生成大体积 payload（约 1 GB，注意 5.7 G 剩余空间）=="
  mkpayload clay-node 22 opt/node22 usr/bin/node usr/bin/npm usr/bin/npx usr/bin/corepack
  mkpayload clay-spark-store 5.4.0 opt/spark-store usr/bin/spark-store usr/share/applications/spark-store.desktop usr/share/polkit-1/actions/store.spark-app.spark-store.policy usr/share/polkit-1/actions/store.spark-app.apm-uninstaller.policy
else
  echo "== clay-node / clay-spark-store 端口已就绪，payload 未切（需要时 BIG=1 重跑，约 +1 GB）=="
fi

echo
echo "==== 端口清单 ===="
for d in "$PORTS"/clay-* "$PORTS"/doas-lite; do
  [ -d "$d" ] && printf '%-28s %s\n' "$(basename "$d")" "$(awk -F= '/^version=/{v=$2} /^description=/{d=$2} END{print "v"v}' "$d/spkgbuild" 2>/dev/null)"
done
echo "==== payload 清单 ===="
for f in "$SRC"/*.tar "$SRC"/*.tar.gz; do [ -f "$f" ] && printf "  %-6s %s\n" "$(du -h "$f" | cut -f1)" "$(basename "$f")"; done
