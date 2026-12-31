# clay 未打包组件账本（MANIFEST）

根树：`/media/her/storage/clay`（`/dev/sda5`，LFS 13.1-systemd）
生成时间：2026-12-31 16:35 ｜ 条目：87 行（86 个路径 + 表头）
配套文件：`manifest.tsv`（逐文件明细）· `summary.md`（统计）· `verify.sh`（校验）· `REPLAY.md`（重放）

## 这份账本要解决什么

clay 里装了 scratchpkg，但数据库只有 8 个包（`boost enchant fcitx5 fcitx5-chinese-addons libime nlohmann-json hello hello-tools`，12-21 反切实验的产物），`scratch`/`pkgbuild`/`pkgadd` 连 PATH 都没进。这几轮装的东西全是手工 `install/cp` 落盘，**没有任何卸载/依赖/重放记录**。

所以这里不改打包体系，只先把「谁在磁盘上、多大、什么版本、从哪来、怎么重放」记全。真要进包管理器是下一步（见文末）。

## 组件总表

| 组件 | 版本 / 内容 | 落点 | 体积 | 来源 | 重放 |
|---|---|---|---|---|---|
| `nss-nspr` | NSS 3.126 + NSPR 4.40 | `/usr/lib64/lib{nss,nspr,softokn,freebl,…}.so` 共 13 个 | 5.1 MB | 源码与构建目录 `/media/her/vg_data/build-extra/nss-build`（304 M）；旧库备份 `/media/her/vg_data/build-extra/nss-backup-3.110` | `work/stage11b-install-nss.sh` |
| `cups` | CUPS 2.4.19（`libcups.so.2` 596 KB） | `/usr/lib64/libcups*.so*` | 596 KB | **源码未留存**，需重新下载 | `work/stage1-x-cups.sh`（内含取源码步骤） |
| `tools` | aria2 1.37 薄壳、curl 8.21、zenity 3.44.6、libnotify 0.8.8、desktop-file-utils 0.28、bubblewrap 0.11.2、fuse3 3.18.2、unzip 兼容层、xdg-utils 兼容层 | `/usr/bin/{aria2c,curl,zenity,notify-send,desktop-file-validate,bwrap,fusermount3,unzip,xdg-open,xdg-mime,xdg-settings}` | 1.3 MB | 源码多已清，脚本里有 URL | `stage2-tools.sh` / `stage12-aria2-shim.sh` / `install-shim-unzip.sh` / `stage2d-zenity.sh` / `stage5-integration.sh` |
| `node22` | Node 22 预编译 | `/opt/node22`（`bin/node` 124 MB） | 188 MB | **压缩包未留存**，需重新下载 | `stage2-tools.sh` |
| `spark-store` | 星火商店 5.4.0（Electron 37） | `/opt/spark-store`、`/usr/bin/spark-store`、desktop、polkit action | 744 MB | 源码 `/media/her/vg_data/build-extra/spark-store-src`（553 M）+ 离线包 `spark-store-lfs-offline`（618 M） | `stage3-build-app.sh` → `stage13-ssinstall.sh` |
| `apm` | APM 运行时 + 已装应用（`htypaint`/`minesweep`/`yincolor.qarchiver`/`com.wingsummer.winggifeditor`，后者缺 DTK 未启用） | `/var/lib/apm`、`/usr/bin/pkexec`（自编白名单转发）、`/opt/apm` | 4.1 GB | `/media/her/vg_data/build-extra/apmdeb`（1.0 G）+ `amber-pm-bookworm_12.10.12_amd64.deb`（506 M） | `stage7-apm-deps.sh` → `stage8-apm-install.sh` |
| `doas` | doas-lite（自编，setuid 4755，无口令） | `/usr/bin/doas`、`/etc/doas.conf` | 24 KB | **源码在树内自带** `/usr/local/src/doas-lite.c`（3.5 KB） | 完全自包含，见 REPLAY 第 L1-1 |
| `seat` | `seatd.service` + `multi-user.target.wants` 两个软链 + `tmpfiles.d/clay-runtime.conf` | `/etc/systemd/**`、`/etc/tmpfiles.d/` | 384 B | 本次手写 | `stage22-clay-seatd.sh` |
| `wifi` | `wifi-autoconnect.service`、override（改 `ExecStart=wifi-boot`、150 s）、`25-wlan.network`、两份 `wpa_supplicant-*.conf` | `/usr/lib/systemd/system/`、`/etc/systemd/`、`/etc/wpa_supplicant/` | 952 B | 其中 `wpa_supplicant-wlp2s0.conf` 为 `root:600`，**宿主不可读**（已标注） | 见 REPLAY 第 L1-4 |
| `jpeg8` | `libjpeg.so.8.0.2`（JPEG 8 ABI，给 `bennu-decoder`） | `/usr/lib64/`、`/usr/lib/` | 369 KB | 宿主 WPS：`/opt/kingsoft/wps-office/office6/libjpeg.so.8.0.2` | 一条 `install` + 两个 `ln -s` |
| `clay-scripts` | 19 个自写脚本（桌面/会话/书签/截图/网络/取证/商店） | `/usr/local/bin/` | 60 KB | 本次手写，`.bak-<ts>` 备份同类目录内 | 树内文件直接复制即用 |
| `skel` | `.bashrc`、`.bash_profile`、`user-dirs.dirs`、`gtk-3.0/` | `/etc/skel/` | 2.5 KB | 本次手写 | 见 REPLAY 第 L1-2 |
| `mime` | `mimeapps.list`（8 条 image/* → swayimg）、`swayimg.desktop`、`htypaint.desktop`、`minesweep.desktop` | `/usr/share/applications/` | 1.4 KB | 本次手写 + APM 入口 | 见 REPLAY 第 L1-3 |
| `identity` | 账号与组：`clay`(1001)、`seat`(992:clay) | `/etc/passwd`、`/etc/group` | 1.5 KB | 系统文件，记录 sha256 供比对 | 见 REPLAY 第 L1-5 |
| `certs` | `cert.pem` → `ca-certificates.crt` | `/etc/ssl/` | 212 KB | 软链 | 见 REPLAY 第 L1-6 |

## 大文件说明（未做 sha256）

账本对 ≤32 MB 的文件记 sha256，超出的只记体积（逐个哈希 1 GB 级 electron/APM 包没有意义）。这些用体积 + 日期判断：

| 路径 | 体积 |
|---|---|
| `/opt/spark-store` | 779 MB（`du -sb`） |
| `/opt/node22` | 196 MB |
| `/var/lib/apm` | 4.38 GB |

## 怎么用

```bash
cd /media/her/storage/clay/media/her/vg_data/build-extra/clay-manifest

# 重新生成（树有变化后）
bash gen-manifest.sh

# 复核：谁被改了、谁丢了
bash verify.sh                       # 默认 /media/her/storage/clay
bash verify.sh /other/mount/clay     # 换挂载点也适用
```

`verify.sh` 输出三类行：`变化 <path>`、`丢失 <path>`、末尾一行统计。`unreadable` 的条目（`wpa_supplicant-wlp2s0.conf`）会跳过哈希比较。

## 边界（说清楚，免得误信）

1. 只覆盖「系统层手工落盘」的部分；APM 装的应用由 APM 自己登记在 `/var/lib/apm`，账本只记了目录体积
2. `/opt/spark-store`、`/opt/node22`、`/var/lib/apm` 只记树体积，内部文件没有逐个哈希
3. `wpa_supplicant-wlp2s0.conf` 是 `root:600`，宿主读不到，账本里标了 `不可读`
4. 这不是包。没有依赖图、没有卸载路径、没有 post-install 钩子——只是「可核对、可重放」的最低成本账本

## 下一步（要真打包时的顺序）→ 已落地为 spkgbuild 端口

原计划四步已按 scratchpkg 的 `spkgbuild` 机制做完小件部分，详见同目录 `PACKAGING.md`：

1. 工具不用再装：`scratch`/`pkgbuild`/`pkgadd`/`pkgdel`/`portsync` 早在 12-31 04:10 就在 `/usr/bin`（我此前说"没装"是查错文件名，已更正）
2. 小件 11 个 payload 已切好（约 8 MB）：`clay-nss` `clay-cups` `clay-tools` `clay-jpeg8` `clay-seat` `clay-wifi` `clay-skel` `clay-mime` `clay-session` `clay-apm` + 真源码端口 `doas-lite`
3. 大件只建了端口、payload 待切：`clay-node`（196 MB 树）、`clay-spark-store`（744 MB 树），切要 `BIG=1 bash mk-ports.sh`，约 +1 GB，当前 sda5 只剩 5.7 G
4. `cups`、`nss-nspr` 没有走编译端口，直接按现行根树重打包（源码仍在 `/media/her/vg_data/build-extra/nss-build`、`/media/her/vg_data/build-extra/apmdeb`）
5. 全部 `lfs-*` 端口仍缺 payload，`lfs-base` 要按它注释里的排除清单切，单独一轮做

## 2026-12-31 17:05 更新：这批组件已全部进包管理器

13 个 `clay-*`/`doas-lite` 端口已实装（db 21 个包），详见 `PACKAGING.md`。有两点会让人对不上账：

1. **本账本已按装完后的现状重生成**；装包前的基线保留在 `manifest.pre-pkg.tsv`（21 个 ELF 被 pkgbuild 默认 strip，体积少了几个 KB，功能无损）
2. **装包会覆盖同名文件**：`pkgbuild -i` 把这些路径从"手工落盘"变成"包管理器所有"，之后改动应走端口 + `pkgbuild -f -r`，不要再手改
