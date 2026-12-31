# 构建链路：星火商店 5.4.0（Vite + Electron）

这份文档记录**从源码到可运行的商店**需要什么、跑什么命令，以及哪些东西只在构建期出现、装好之后可以扔。

## 一句话区分

- **构建依赖**：Node 22 + npm、`node_modules`（30 个 devDeps）、Electron 预编译包、编 NSS/CUPS 用的 gcc/make 与源码。**装在最终机器上的包里不含这些。**
- **运行时依赖**：33 个共享库（其中 5 个在包内、4 个来自 `clay-nss`、1 个来自 `clay-cups`、其余来自基础镜像）、一批外部命令、setuid 位与 polkit 策略。

`scratchpkg` 的 `depends` 文件只表达运行期安装顺序，所以构建依赖不写进端口——这是刻意的，不是遗漏。

## 需要的材料

| 材料 | 体积 | 说明 |
|---|---|---|
| 商店源码树 | 553 M（含 `node_modules` 511 M） | 上游 5.4.0 源码，`package.json` 里 `main: dist-electron/main/index.js` |
| Electron 预编译包 | `electron-v37.2.5-linux-x64.zip` | 解出来的 `electron` 目录 286 M（含 `libEGL/libGLESv2/libffmpeg/libvk_swiftshader/libvulkan`） |
| Node 22 + npm | — | `clay-node` 提供 |
| NSS/NSPR 源码 | — | 编 `clay-nss` 用，产物装 `/usr/lib64` |
| CUPS 源码 | 约 8 M | 编 `clay-cups`（只用 `libcups.so.2`/`libcupsimage.so.2`） |

## 构建步骤

```bash
# 1) 装前端依赖（跳过联网拉 Electron 与 Playwright 浏览器，走镜像源）
cd <src>
export ELECTRON_SKIP_BINARY_DOWNLOAD=1
export PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1
export npm_config_registry=https://registry.npmmirror.com
npm ci --no-audit --no-fund

# 2) 只跑前端构建，不跑 electron-builder
npm run build:vite          # = vue-tsc --noEmit && vite build --mode production

# 3) 产物
ls dist dist-electron       # dist 1.8 M（渲染进程静态资源）、dist-electron 1.5 M（主进程）
```

上游还有一条完整脚本 `npm run build` = `vue-tsc --noEmit && vite build && electron-builder --config electron-builder.yml --linux dir`。本机**没有走 electron-builder**：直接解 Electron 预编译包，把 `dist`、`dist-electron`、`package.json`、`icons` 手工摆成 `/opt/spark-store` 的布局，更省事也不必信任打包器的布局假设。

## 装配后的布局

```
/opt/spark-store/
├── electron/        286 M  Electron 37.2.5 运行时（chrome-sandbox 需 4755）
├── dist/            1.8 M  渲染进程
├── dist-electron/   1.5 M  主进程
├── extras/                 polkit 策略等
├── icons/                  图标
├── node_modules/    511 M  ← 构建残留，运行期不需要
└── package.json
```

## 为什么 `node_modules` 运行期不需要

查了 `dist-electron` 下所有 `require("…")`：除了 Node 内置模块（`fs`/`path`/`child_process`/`http` 等）和 `electron` 本身，没有第三方包引用。说明 vite 已经把业务代码打包进去，运行时只靠 Electron 自带的 Node。

`node_modules` 里那 30 个 devDeps 的用途：

| devDep | 用途 |
|---|---|
| `electron` | 外壳（构建期只需要它的 `dist`，`ELECTRON_SKIP_BINARY_DOWNLOAD=1` 时不会联网下载） |
| `vite`、`@vitejs/plugin-vue` | 前端打包 |
| `typescript`、`vue-tsc` | 类型检查（`vue-tsc --noEmit` 是构建第一步，类型错就中断） |
| 其余 | 样式、lint、测试等辅助工具 |

5 个 `dependencies`（`axios`、`pino`、`tailwindcss`、`@tailwindcss/vite`、`vue-virtual-scroller`）也都被 vite 打进产物，不进运行期依赖。

## 运行期真正需要的（复习）

- 库：`clay-nss` 4 个（`libnspr4`/`libnss3`/`libnssutil3`/`libsmime3`）、`clay-cups` 1 个（`libcups.so.2`）、其余 27 个来自基础镜像
- 命令：`apm`、`aria2c`、`curl`、`zenity`、`notify-send`、`pkexec`、`bwrap`、`fusermount3`、`unzip`、`tar`、`xz`、`zstd`（`gpgv` 可选）
- 隐性：`chrome-sandbox`/`fusermount3` 的 4755 位、两个 polkit 策略、`/etc/ssl/cert.pem`

完整运行时清单见 `PACKAGING.md` 与端口 `clay-spark-store` 的 `depends`（4 行：`clay-nss`、`clay-cups`、`clay-tools`、`clay-apm`）。
