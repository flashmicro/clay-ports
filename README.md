# clay-ports

`clay` 系统的 scratchpkg 本地端口树（`spkgbuild`）：一台自建 LFS 13.1-systemd + labwc 纯 Wayland 机器上**自己写的那部分**包定义。上游端口（`main`）由 `portsync` 从 venomlinux 仓库拉取，不在本仓库里。

**仓库里只有端口定义文本，没有任何二进制、源码压缩包或构建产物**（见文末「不收录什么」）。

## 结构

```
local/                    自建端口（27 个）
  clay-*                  12 个：星火商店体系与桌面组件，全是"重打包端口"
  doas-lite               真源码端口（4 KB 源码包，仓库里不含源码，需自备）
  hello  hello-tools      联调用的样例端口
  lfs-*                   14 个：LFS/BLFS 系统骨架端口（暂未切 payload）
tools/
  mk-ports.sh             从现行根树切 payload 并生成重打包端口
  runpkg.sh               宿主侧把根树 bind 成 / 起伪 root 跑 pkgbuild，免进目标机控制台
docs/
  PACKAGING.md            scratchpkg 机制与八个坑
  BUILDING.md             构建链路：Node/npm、Vite、Electron 预编译，以及构建期与运行期的分界
```

每个端口目录里最多三种文件：

| 文件 | 作用 |
|---|---|
| `spkgbuild` | 端口描述。`pkgbuild` 只读**当前目录**的它，所以要先 `cd` 进端口目录 |
| `depends` | 依赖清单，一行一个包名。生效的是这个文件，不是 `spkgbuild` 里的 `depends=` 变量 |
| `*.tar.gz` | 源码包。本仓库不含，需要时自行放回端口目录 |

## 用法

在目标机上把仓库放到 `/usr/ports/local`（或任意目录），并在 `/etc/scratchpkg.repo` 里加一行。**本地仓库不要写 URL**，`portsync` 会自动跳过：

```
/usr/ports/main         https://codeberg.org/venomlinux/main
/usr/ports/local
```

然后：

```bash
scratch path clay-nss             # 端口位置
scratch depends clay-spark-store  # 依赖
scratch deplist clay-spark-store  # 完整安装顺序（依赖在前）
scratch info clay-nss             # 版本与是否已装
scratch install -y clay-spark-store

# 或者不走 scratch，直接单端口构建
cd /usr/ports/local/clay-nss && pkgbuild -i -c
```

`-c` 表示忽略冲突（首次接管盘上已存在的文件必须加）；改了东西重装用 `pkgbuild -f -r -c`。

## 两类端口

**重打包端口**（`clay-*` 全部）：不编译，直接把根树上已经跑通的成品文件切成 tar 当 payload。这类端口的 `source=""`，`build()` 只做解包：

```sh
source=""
nostrip=".*"          # 这版 pkgbuild 里是死配置，见 docs/PACKAGING.md 坑 4
NO_STRIP="yes"        # 真正关 strip 的开关
PAYLOAD=/var/cache/scratchpkg/sources/<name>-<version>.tar   # 必须写根内绝对路径

build() {
	[ -f "$PAYLOAD" ] || { echo "payload 缺失: $PAYLOAD" >&2; return 1; }
	tar -C "$PKG" -xpf "$PAYLOAD" --no-same-owner || return 1
}
```

payload 不在仓库里（它就是二进制），要用 `tools/mk-ports.sh` 从一台已经装好的机器上切出来：

```bash
C=/path/to/rootfs bash tools/mk-ports.sh          # 小件，约 8 MB
C=/path/to/rootfs BIG=1 bash tools/mk-ports.sh    # 连 spark-store(759M)/node(192M) 一起切
```

**源码端口**：`source=` 指向端口目录里的源码包，`build()` 里编译安装（`doas-lite` 是这样，`hello` 也是）。

## 会话启动链（`clay-session` 端口里的会话文件）

这套机器没有 systemd-logind，图形会话降权给普通用户时，`libseat` 的 `builtin` 后端非 root 必然失败（打不开 tty、拿不到 DRM）。所以会话链是：

1. `getty@tty1` 覆盖成 `--autologin clay`（`etc/systemd/system/getty@tty1.service.d/autologin.conf`）
2. clay 登录进 tty1 时，`.bash_profile` 末尾的钩子 `exec /usr/local/bin/clay-start`（`CLAY_DESKTOP=0` 可禁用，落回普通 shell）
3. `clay-start`：建 `/run/user/1001` → 确保 `/run/seatd.sock`（systemd 已起就直接用，缺了用 `doas` 自拉）→ 等 `/dev/dri/card*` → 设 `LIBSEAT_BACKEND=seatd`、`WLR_RENDERER=gles2` → `exec labwc`
4. `labwc` 的 autostart 再拉 `clay-session`（壁纸、fcitx5、waybar 常驻）
5. `getty@tty2` 保留 `--autologin root`，作桌面坏掉时的救援口（`Ctrl+Alt+F2`）；tty1 上也能 `doas bash` 拿 root

root 侧的准备单独一个 unit：`clay-session-prep.service`（同样 `Before=getty@tty1.service`）跑 `/usr/local/bin/clay-session-prep`，做只有 root 能做的事——`/dev/tty1` 归 clay、`/run/user/1001` 归 clay、seatd 在跑且 socket 是 `seat` 组 0660、等 `/dev/dri/card*`，日志 `/var/log/clay-session-prep.log`。这一套是从原来"root 登录再 `su clay`"那条可用的链里抽出来的，避免普通用户拿不到 tty/DRM。

`clay-session-prep` 还负责两件 root 才能做的事：把 `doas/pkexec/fusermount3/polkitd/chrome-sandbox` 等 setuid 程序归位成 `root:root 4755`（宿主侧伪 root 装包会把属主落成宿主用户，4755 就失效，`doas` 会报“未设置 setuid root”）；以及把 Magic SysRq 掩码设为 1（`/etc/sysctl.d/99-clay-sysrq.conf`），供图形/IO 挂死时用键盘走有序重启。

`clay-start` 把 labwc 的 stdout/stderr 与退出码全部落到 `/tmp/clay-labwc.log`；gles2 失败会用 `pixman` 再试一次；仍然失败就 dump `doas dmesg`、`coredumpctl`、`journalctl -u getty@tty1` 到同一日志，并把用户落到 clay 的交互 shell（`clay-start` 重试、`doas bash` 拿 root），不再无限重启登录。

`.bash_profile` 与 waybar 配置归普通用户/root 所有，包管理器（伪 root 跑 `pkgbuild`）改不动别人的家目录，所以用一个一次性 unit 补齐：`clay-provision.service`（`Before=getty@tty1.service`，`ConditionPathExists=!/var/lib/clay-provision.done`）跑 `/usr/local/bin/clay-provision`，幂等追加 profile 钩子、给 waybar `custom/*` 补 `"return-type": "json"`，日志在 `/var/log/clay-provision.log`。

## lfs-* 重打包端口：整棵树分批

`clay-*` 收的是手工落盘的工具；LFS 本体（内核与模块、工具链、桌面库、文档）是另一组 `lfs-*` 端口，同样不编译，只是清单按块切。切块规则写死在 `tools/mk-lfs-ports.sh` 里，**按顺序先到先得，一块文件只归一个端口**：

| 端口 | 收什么 | 条目 | 未压缩 | payload |
|---|---|---:|---:|---:|
| `lfs-kernel` | `boot/`、`lib/modules/` | 694 | 90 MB | 27 MB |
| `lfs-toolchain` | `usr/include/`、`usr/lib{,exec}/gcc/`、`libstdc++/libgcc/libgomp/…`、`gcc/as/ld/objdump` 等 | 7174 | 283 MB | 80 MB |
| `lfs-python` | `usr/lib/python3.14/`、`usr/include/python3.14/`、`libpython3`、`python3/pip3/idle3` | 7152 | 123 MB | 36 MB |
| `lfs-docs` | `usr/share/{doc,info,man,locale}/` | 20420 | 290 MB | 67 MB |
| `lfs-fonts` | `usr/share/{fonts,fontconfig}/` | 72 | 27 MB | 13 MB |
| `lfs-wayland` | `libwayland*`、`libxkbcommon*`、`usr/share/wayland{,-protocols}/`、`wayland-scanner` | 136 | 2.0 MB | 424 KB |
| `lfs-cairo` | `libcairo*`、`libpixman-1*` | 12 | 3.0 MB | 1.2 MB |
| `lfs-graphics` | `usr/lib64/dri/`、`libGL/EGL/GLES/gbm/drm/vulkan*` | 29 | 26 MB | 5.0 MB |
| `lfs-gtk3` | `libgtk-3/libgdk-3/libatk/libatspi`、`usr/share/{icons,mime,glib-2.0}` | 15588 | 56 MB | 11 MB |
| `lfs-desktop` | `labwc/foot/waybar/swaybg/swayimg/grim`、`libwlroots/libfcft/libscenefx`、对应 share 目录 | 101 | 8.7 MB | 2.6 MB |
| `lfs-firefox` | `/opt/firefox/` 整树（上游 linux-x64 解包，含自带 gtk3-x11）+ `usr/local/bin/firefox` 启动器 | 80 | 344 MB | 110 MB |
| `lfs-base` | 整棵树减去上面全部、减去下表排除项 | 25826 | 1.2 GB | 282 MB |

合计约 2.5 GB 未压缩 / 635 MB 压缩。切法：

```bash
C=/path/to/rootfs bash tools/mk-lfs-ports.sh --list          # 只算体积，不落盘
C=/path/to/rootfs bash tools/mk-lfs-ports.sh                 # 全部切（xz -1，双核 i3 约 4 分钟）
C=/path/to/rootfs bash tools/mk-lfs-ports.sh --only lfs-base  # 单切某一块
C=/path/to/rootfs bash tools/verify-lfs-payloads.sh           # 条目数 / 越界路径 / 抽样 sha256
```

几条硬规则，改清单前先看：

1. **不和包管理器打架**：`/var/lib/scratchpkg/db/*` 里已认领的文件一条都不进 `lfs-*`（当前排除 44638 条）。
2. **清单扁平化 + `tar --no-recursion`**：清单是逐个文件（目录也在内），靠 `--no-recursion` 保证不顺着目录把排除项卷进来——否则 `var/lib` 会把 4.3 GB 的 `/var/lib/apm` 数据一起打包。
3. **必须写 `NO_STRIP="yes"`**：重打包端口的 `nostrip=".*"` 在这版 pkgbuild 里是死配置（见 `docs/PACKAGING.md` 坑 4），真正关 strip 的是环境变量 `NO_STRIP`。不写它，装出来的二进制会被 strip，字节和原树不一致（`foot`、`wayland-scanner` 都这样被改过）。
4. **排除的是数据和凭据，不是"不重要"**：`proc sys dev run tmp var/cache var/log var/lib/{apm,scratchpkg} home media mnt build-extra usr/ports opt`、`etc/shadow* etc/gshadow* etc/sudoers* etc/credstore* etc/ssh etc/ssl/private root`。口令和主机私钥不进分发包。
5. **`/opt` 归应用端口**（`firefox`、`node22`、`spark-store` 是独立安装物），`lfs-base` 不碰。

装的时候必须带 `-c`（盘上这些文件早就存在）：

```bash
C=/path/to/rootfs bash tools/runpkg.sh 'cd /usr/ports/local/lfs-wayland && pkgbuild -i -c'
```

注意：payload 由 whom 跑 `pkgbuild` 谁就落谁的属主（宿主侧伪 root 装出来是宿主用户），所以装 `lfs-base` 会把 `doas` 之类 4755 的 setuid 程序一起刷成普通位。这在目标机器上可以接受——重启后 `clay-session-prep.service` 会把 setuid 归位；但日常机器没必要装 base，它主要是给"新机器重放"用的。

`lfs-firefox` 的前身是 `lfs-doubao-cli`——目标机 `/opt` 里从来没有 `doubao`，那个定义是空壳，已删。现在 `/opt` 的归属是：`firefox` → `lfs-firefox`、`spark-store` → `clay-spark-store`、`node22` → `clay-node`（22，5867 条目 / 192 MB，含 `/usr/bin/{node,npm,npx,corepack}` 四条软链）。

`lfs-firefox` 的两条边界：`/opt/firefox/updates/*.log` 与 `update_telemetry.json` 是 root 0600 的运行期状态，读不到也不该进包，payload 里会少这三条；`/opt/firefox` 在当前机器上是 `root:root`（早先真 root 装的），伪 root 装包改不动它的属主，所以在这台上重复装 `lfs-firefox` 会打 `Cannot utime/chown` 警告、内容不变——端口真正生效的场景是新机器（目录还不存在时）。

## `/usr/local/bin` 与调试备份归谁

`/usr/local/bin` 是这套系统里唯一"人手写出来的东西"的落脚点，26 个文件现在**全部有包**，没有一个是靠 `lfs-base` 兜的：

- `clay-session`（`1.0-9`，25 个）：会话链 `clay-desktop/clay-start/clay-session/clay-session-prep/clay-provision`、电源 `clay-power`、日常工具 `shot/wifi/wifi-boot/wifi-setup/fm/picview/xdg-open/netdiag/verify-input/viewer-selftest/clayedit/itstool/flickos-session/swayimg`、商店取证 `spark-store-user/spark-store-diag/store-evidence/store-install-probe`，外加 6 个 systemd 文件（两个 oneshot unit、两个 `tty1/tty2` autologin 覆盖）
- `lfs-firefox`：只剩 `firefox` 启动器

调试期留下的 `*.bak-<时间戳>`、`*.builtin-*`、断链 `QArchiver`（指向 APM 应用目录）共 14 个，已挪到 `/var/backups/clay-debug-20261231/`，不删也不进包；生成器另有两条硬排除：`var/backups` 整目录、以及 `*.bak|*.bak-*|*.bak2-*|*.orig|*.rej` 通配（`etc/group.bak-*`、`etc/resolv.conf.bak-*`、`usr/bin/spark-store.bak-*` 就是这么被挡住的）。

## payload 账本

`docs/payloads.sha256` 是 `/var/cache/scratchpkg/sources/` 里全部 payload 的校验和（`clay-*` 与 `lfs-*` 都在内），`docs/manifest.tsv` 是 clay 侧手写件的逐文件 sha256 账本（89 条，`tools/gen-manifest.sh` 生成、`verify` 复核 89/0/0 一致）。

## 不收录什么

- `*.tar.gz` 源码压缩包（`hello-1.0.tar.gz`、`doas-lite-1.0.tar.gz`）
- payload tar（`/var/cache/scratchpkg/sources/` 里的 `<name>-<version>.tar`，本质是二进制快照）
- `pkgbuild` 生成的 `.pkgfiles`、`.checksums`（可重建；前者是本机装了什么文件的长清单）
- `spkgbuild.orig` 之类的临时备份
- 任何口令：无线配置 `wpa_supplicant-*.conf` 不进包也不进仓库
- APM 应用目录 `/var/lib/apm`（那是数据，不是包）

## 已知状态

- 14 个 `clay-*`/`doas-lite` 包已在目标机器实装，`/var/lib/scratchpkg/db` 23 个包（`clay-session` 已到 `1.0-9`）
- `lfs-*` 共 12 个端口（`lfs-doubao-cli` 已换成 `lfs-firefox`），全部 12 个 payload 都已切好并抽查通过；`lfs-wayland`、`lfs-desktop`、`lfs-firefox` 已实装验证（树内 `labwc 0.20.3`、`foot 1.28.0`、`waybar 0.16.0`、`Firefox 162.0.2` 均可跑）
- 换机重放需要自己准备：cups 源码（约 8 MB）、node22 官方压缩包（约 28 MB，`BIG=1` 跑 `mk-ports.sh` 才切 `clay-node`/`clay-spark-store` 的 payload），或者直接用重打包端口从现成根树切
- 构建中间物（源码树、离线包、账本）已从 clay 根树搬到 `/media/her/vg_data/build-extra`（4.7 GB，vg_data 分区），`/media/her/storage/clay/build-extra` 只留一个软链；账本脚本在 `clay-manifest/` 下
- `/opt/node22`(186 MB) 归 `clay-node` 端口；它的 payload 是未压缩 `.tar`（192 MB，比 xz 大一倍但省切包时间），四条 `/usr/bin` 软链原先漏在包外、现已补进 payload 与 db
