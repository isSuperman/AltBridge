# AltBridge

把 GitHub 仓库的 Release 自动转成 **AltStore / SideStore 应用源**，自带网页管理页和 iOS 客户端。

添加一个仓库（`owner/repo`），AltBridge 就会读取它带 `.ipa` 的 Release，
生成标准的应用源 JSON：应用名、图标、版本历史、大小、最低系统版本、SHA256、
更新日志（自动整理成纯文本，可选翻译成简体中文）。把源地址粘贴到
SideStore / AltStore 里即可安装和更新。

## 功能

- **服务端**：单容器 Docker 部署，纯 Node，无需数据库；配置与缓存都在 `/data`。
- **源图标**：内置默认图标（本站 `/icon.png` 提供，不依赖图床）；
  管理页 / iOS 客户端里可换成任意图片链接，或直接上传本地图片保存到服务端。
- **应用图标识别**：从仓库的 appiconset、散放的 `Icon-1024.png` / `AppIcon*.png`
  等文件识别图标，找不到时从 IPA 本体提取，实在没有才回退仓库头像。
- **源内排序**：默认按名称升序，可切换按添加时间（网页后台与 iOS 客户端均可设置）。
- **仓库管理**：添加 / 隐藏 / 排序 / 删除仓库，批量导入导出，合并外部源（别人的 apps.json）。
- **GitHub 镜像加速**：内置镜像列表 + 自动测速选最快，适合直连 GitHub 不通的环境。
- **IPA 备份**：有更新时后台把最新版 IPA 存到本地，每个 App 保留 3 个版本，可下载 / 删除。
- **描述本地化**：可选把英文描述和更新日志用 LLM 翻成简体中文（OpenAI 兼容接口）。
- **网页管理页**：仪表盘概览（状态、缓存、镜像、服务端版本与构建时间）、一键复制源地址，
  收录 / 服务端 / 备份 / 源地址四个分区，浅色深色自动适配。
- **iOS 客户端**：原生 UIKit 管理端（Liquid Glass 适配），浏览源应用、管理收录与外部源、
  查看 IPA 备份、改全部服务端设置；可一键导入 LCSign 签名安装（直连 / 镜像可选）。

## 快速开始（Docker）

```bash
git clone https://github.com/isSuperman/AltBridge.git
cd AltBridge
docker compose -f docker/docker-compose.yml up -d --build
```

打开 `http://<你的IP>:8080/admin`，用容器日志里打印的管理密钥登录，
添加仓库后，把 `http://<你的IP>:8080/` 作为源地址添加到 SideStore / AltStore。

首次启动会自动生成管理密钥，存在 `/data/admin.key`，重启不变；
想固定密钥就设置环境变量 `ADMIN_KEY`。

### 离线导出（群晖 / NAS）

```bash
docker/export-image.sh          # 构建 linux/amd64 并导出 altbridge-server-<版本>-linux-amd64.tar
docker/export-image.sh both     # amd64 + arm64 都导出
```

群晖导入：**Docker 套件 → 映像 → 新增 → 从文件添加** → 选 tar。
或命令行 `docker load -i altbridge-server-<版本>-linux-amd64.tar` 后 `docker run`（参数见下）。

```bash
docker run -d --name altbridge \
  -p 8080:8080 \
  -v altbridge-data:/data \
  -e TZ=Asia/Shanghai \
  --restart unless-stopped \
  altbridge-server:latest
```

### 环境变量

配置项都在管理页里改，环境变量只保留启动必需的：

| 变量 | 默认 | 说明 |
|---|---|---|
| `PORT` | `8080` | 监听端口 |
| `ADMIN_KEY` | 自动生成 | 管理页密钥；不设则生成并存入 `/data/admin.key` |
| `GH_TOKEN` | 空 | 可选初始 GitHub Token，之后可在管理页里改；不填受匿名限额（60 次/小时） |
| `DATA_DIR` | `/data` | 配置与缓存目录（挂载卷） |
| `CACHE_DIR` | `<DATA_DIR>/cache` | 缓存目录，一般不用改 |

### 管理页可配置的项

登录 `/admin` 后能改，全部存在 `/data` 里，改完立刻生效：

| 配置 | 默认 | 说明 |
|---|---|---|
| 源名称 | `My Apps` | 显示在 AltStore / SideStore 里的标题 |
| 源图标 | 默认图标 | 留空用本站 `/icon.png`，可填 http/https 图片链接或上传本地图片（≤2MB） |
| 源内应用排序 | 按名称升序 | 也可按添加时间；改完源自动重建 |
| 仓库列表 | 空 | 要转换的 GitHub 仓库，支持批量导入 |
| 外部源 | 空 | 别人做好的 `apps.json` 链接，原样合并 |
| GitHub 镜像 | 直连 | 代理前缀，可测速后决定；也可自动选最快的；可选主源里也使用镜像地址 |
| 缓存刷新间隔 | `600` 秒 | 主源多久重建一次（30 秒 ~ 1 天） |
| 包含预发布 | 关 | 是否连 beta / alpha 版本一起列出 |
| GitHub Token | 环境变量 | 页面填写 / 替换 / 清除，**不会回显** |
| 备份 IPA | 关 | 有更新时把最新版 IPA 存到 `DATA_DIR/ipa-backups/`（仅 Docker 版） |
| 描述本地化 | 关 | 英文描述 / 更新日志翻成简体中文（需配 LLM） |

默认值集中定义在 `server/src/watch.mjs` 顶部的 `DEFAULTS` 对象里。

## iOS 客户端

原生 UIKit（iOS 16+，iPhone / iPad，iOS 26 上自动使用原生 Liquid Glass），
四个标签页：**源应用、收录仓库、IPA 备份、服务端**。
连接服务器地址 + 管理密钥后即可使用，管理密钥只存在设备钥匙串里。

- **源应用**：源卡片（图标、应用数、一键复制源地址 / 分享）、搜索、排序，
  详情看版本历史与 SHA256；一键导入 LCSign（直连 / 使用镜像可选，带 SHA256 校验）。
- **收录仓库**：每行显示源里对应应用的图标、名称与简介，添加 / 隐藏 / 排序 / 删除，
  批量导入导出，合并外部源。
- **IPA 备份**：按应用分组（图标 + 版本数 + 总大小），下载、删除，
  或一键导入 LCSign（直连服务端备份 / 镜像下载可选）。
- **服务端**：服务器状态、源缓存、服务端版本与构建时间、源名称 / 图标（链接或相册上传）、
  排序方式、预发布、缓存间隔、GitHub Token、镜像测速与自动选择、备份开关、描述本地化。
- 桌面图标与启动画面均适配浅色 / 深色（及色调）模式。

- 源码：`client/ios/`（含 Xcode 工程，见 [client/ios/README.md](client/ios/README.md)）
- 安装包：[Releases](https://github.com/isSuperman/AltBridge/releases) 里的 `AltBridge-iOS-<版本>.ipa`
  （未签名，用 SideStore / AltStore / Gnoix 等自签工具重签安装）
- 也可以在客户端里一键把源添加到 SideStore / AltStore
- Releases 里客户端只保留最新一个版本，服务端版本全部保留

## 仓库结构

```
AltBridge/
  server/              服务端（业务代码一份，Docker / Worker 两种部署共用）
    worker.js          业务主体（路由 / 缓存 / config 接口）
    admin.html         管理页（构建时打包进 src/admin.mjs）
    src/               source / ipa / icon / mirrors / proxy / watch / version 等业务模块
    node/              Node 适配层：node-server.mjs（Docker 入口）、kv.mjs、worker-entry.mjs
    stubs/             Worker 构建用的 node:fs / child_process 打桩
    scripts/           bundle.sh（Worker 单文件）、build-node.sh（Node 单文件）
    package.json / wrangler.toml / gen-admin.mjs
  client/
    ios/               iOS 客户端（原生 UIKit）
  docker/              Dockerfile、docker-compose.yml、export-image.sh、start.sh
  .github/workflows/   GitHub Actions：iOS IPA（打 ios-v* 标签时构建）、Docker 镜像（手动触发）
  docs/                开发笔记等文档
```

## 开发笔记

实现细节与踩坑记录见 [docs/development-notes.md](docs/development-notes.md)。
