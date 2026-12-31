#!/bin/bash
# runpkg.sh —— 在宿主机上把目标根树当成 /，起一个伪 root 跑 scratchpkg，
# 省得为了装包进目标机控制台敲命令。
#
#   bash runpkg.sh pkgbuild -i clay-mime
#   bash runpkg.sh pkgbuild -i clay-nss
#   bash runpkg.sh scratch list
#
# 只是「把树 bind 成 /」+ userns 里当 uid 0；不 chroot、不 mount 真设备，退出即散。
C=${C:?请用 C=/path/to/rootfs 指定根树}
[ -e "$C/bin/bash" ] || { echo "根树路径无效？$C" >&2; exit 1; }
exec bwrap \
  --bind "$C" / \
  --proc /proc \
  --dev /dev \
  --tmpfs /run \
  --tmpfs /tmp \
  --uid 0 --gid 0 \
  --setenv PATH /usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  --setenv HOME /root \
  --setenv TERM "${TERM:-xterm}" \
  --chdir / \
  /bin/bash -c "$*"
