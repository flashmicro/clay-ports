# scratchpkg 打包机制与踩坑记录

这套端口用 [scratchpkg](https://codeberg.org/venomlinux/scratchpkg)（Venom Linux 的包管理器）。端口描述文件叫 **`spkgbuild`**，构建工具是 `pkgbuild`。

## 树里的布局

| 项 | 路径 |
|---|---|
| 工具 | `/usr/bin/{scratch,pkgbuild,pkgadd,pkgdel,portsync,revdep,xchroot}` |
| 端口 | `/usr/ports/{main,local}/<name>/spkgbuild` |
| 数据库 | `/var/lib/scratchpkg/db/<name>`（首行 `version release`，其后逐行文件清单） |
| 缓存 | `/var/cache/scratchpkg/{sources,packages,work}` |

依赖不是 `spkgbuild` 里的变量，而是端口目录里的 **`depends` 文件**（一行一个包名），`scratch` 的 `get_depends` 读它；`pkgbuild` 根本不看依赖：

```
scratch depends clay-spark-store   # 直接依赖
scratch deplist clay-spark-store   # 完整安装顺序（依赖在前、自己最后）
scratch dependent clay-node        # 反向依赖
```

## 两种端口

**源码端口**：`source=` 指向端口目录里的源码压缩包，`build()` 里编译安装。

**重打包端口（repack）**：不编译，把一台已经跑通的机器上的成品文件切成 tar 当 payload，`build()` 只解包：

```sh
source=""
nostrip=".*"          # 在这版 pkgbuild 里是死配置，见坑 4
NO_STRIP="yes"        # 真正关 strip 的开关
PAYLOAD=/var/cache/scratchpkg/sources/<name>-<version>.tar   # 必须写根内绝对路径

build() {
	[ -f "$PAYLOAD" ] || { echo "payload 缺失: $PAYLOAD" >&2; return 1; }
	tar -C "$PKG" -xpf "$PAYLOAD" --no-same-owner || return 1
}
```

payload 不进仓库（本质是二进制快照），要用 `tools/mk-ports.sh` 从现成根树切：

```bash
C=/path/to/rootfs bash tools/mk-ports.sh          # 小件，约 8 MB
C=/path/to/rootfs BIG=1 bash tools/mk-ports.sh    # 带上大件（数百 MB）
```

## 装：不用进目标机控制台

`tools/runpkg.sh` 用 `bwrap` 把根树 bind 成 `/`，在 userns 里当 uid 0 跑 scratchpkg，退出即散：

```bash
C=/path/to/rootfs bash tools/runpkg.sh 'cd /usr/ports/local/clay-nss && pkgbuild -i -c'
```

- `pkgbuild` 只认选项，**包名来自当前目录的 spkgbuild**，所以必须 `cd` 进端口目录
- 首次接管盘上已存在的文件要加 `-c`，否则报 `File conflict found!`
- 重建用 `-f`，重装用 `-r`，可叠加：`pkgbuild -f -r -c`
- setuid 位实测能保住（`doas`、`fusermount3`、`chrome-sandbox` 装完仍是 `rwsr-xr-x`）

## 仓库注册

`/etc/scratchpkg.repo` 里本地仓库写**不带 URL**的行，`scratch` 只取第一列目录，`portsync` 会显式跳过没有 URL 的仓库（不会当成远端去 clone）：

```
/usr/ports/main         https://codeberg.org/venomlinux/main
/usr/ports/local
```

注册后 `scratch path/depends/dependent/deplist/info/install` 都能用，`scratch install -y clay-spark-store` 会自动按 deplist 排依赖。

## 八个坑

1. **`PAYLOAD` 必须写根内绝对路径**（`/var/cache/scratchpkg/sources/x.tar`）。写宿主机的绝对路径在目标机里不存在，直接报 payload 缺失
2. **源码端口的 `source` 要放在端口目录里**，`pkgbuild` 是从当前目录找 source，不是从 `sources/`
3. **别把整目录塞进端口**。写 `/usr/share/polkit-1/actions` 会把基础系统的全部 polkit 策略吞进包里，db 误认领，`pkgdel` 一跑就删掉别的组件。端口只列自己的文件，逐文件写
4. **`nostrip=".*"` 在这版 pkgbuild 里是死配置**：`strip_files()` 用 `*"$pattern"*` 匹配，引号把 `*` 变成字面量，`.*` 永远匹配不上。真正的开关是 `NO_STRIP`（`pkgbuild` 里硬编码默认 `no`，端口里写 `NO_STRIP="yes"` 才关）
5. **默认 strip 会改 ELF 的 sha256**：包里的二进制比源文件小几 KB，功能无损但账本会对不上。要稳定哈希就 `NO_STRIP="yes"`
6. **重装前先剔 db 里的越界条目**：`-r` 会用旧 db 做删除，db 里错认的文件会被真删。先剔 db 文本（不动文件）再 `-f -r`
7. **`depends` 只是声明，不会自动装**：直接 `pkgbuild -i` 不拉依赖，顺序得手排；要自动就 `scratch install`
8. **strip 只发生在 `pkgbuild` 打包阶段**（`pkg_package` → `strip_files`），`pkgadd` 不 strip，所以打包参数对了，装多少次内容都一样

## 已知状态

- `clay-*` 12 个重打包端口 + `doas-lite` 源码端口可直接构建（`doas-lite` 需自备源码包）
- `lfs-*` 14 个端口只有定义、没有 payload，`pkgbuild` 会报 payload 缺失；`lfs-base` 的范围最大，排除清单写在它注释里，要单独切
- 换机重放需要外部材料：cups 源码（约 8 MB）、node22 压缩包（约 28 MB），或者用重打包端口从现成根树切
