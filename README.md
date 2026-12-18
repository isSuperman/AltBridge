# AltBridge

把 GitHub 仓库的 Release 自动转成 **AltStore / SideStore 应用源**，自带网页管理页和 iOS 客户端。

添加一个仓库（`owner/repo`），AltBridge 就会读取它带 `.ipa` 的 Release，
生成标准的应用源 JSON：应用名、图标、版本历史、大小、最低系统版本、SHA256、
更新日志（自动整理成纯文本，可选翻译成简体中文）。把源地址粘贴到
SideStore / AltStore 里即可安装和更新。

## 功能

- **服务端**：单容器 Docker 部署，纯 Node，无需数据库；配置与缓存都在 `/data`。
- **源图标**：内置默认图标（本站 `/icon.png` 提供，不依赖图床），
  也可以在管理页或 iOS 客户端里换成任意图片链接。
- **仓库管理**：添加 / 隐藏 / 排序 / 删除仓库，批量导入导出，合并外部源（别人的 apps.json）。
- **GitHub 镜像加速**：内置镜像列表 + 自动测速选最快，适合直连 GitHub 不通的环境。
- **IPA 备份**：有更新时后台把最新版 IPA 存到本地，每个 App 保留 3 个版本，可下载 / 删除。
- **描述本地化**：可选把英文描述和更新日志用 LLM 翻成简体中文（OpenAI 兼容接口）。
- **iOS 客户端**：原生 UIKit 管理端，浏览应用源、管理仓库与外部源、查看备份、改全部服务端设置。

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
| 源图标 | 默认图标 | 留空用本站 `/icon.png`，或填任意 http/https 图片链接 |
| 仓库列表 | 空 | 要转换的 GitHub 仓库，支持批量导入 |
| 外部源 | 空 | 别人做好的 `apps.json` 链接，原样合并 |
| GitHub 镜像 | 直连 | 代理前缀，可测速后决定；也可自动选最快的 |
| 缓存刷新间隔 | `600` 秒 | 主源多久重建一次（30 秒 ~ 1 天） |
| 包含预发布 | 关 | 是否连 beta / alpha 版本一起列出 |
| GitHub Token | 环境变量 | 页面填写 / 替换 / 清除，**不会回显** |
| 备份 IPA | 关 | 有更新时把最新版 IPA 存到 `DATA_DIR/ipa-backups/`（仅 Docker 版） |
| 描述本地化 | 关 | 英文描述 / 更新日志翻成简体中文（需配 LLM） |

默认值集中定义在 `server/src/watch.mjs` 顶部的 `DEFAULTS` 对象里。

## iOS 客户端

原生 UIKit（iOS 16+，iPhone / iPad），四个标签页：应用、仓库、备份、设置。
连接服务器地址 + 管理密钥后即可使用；首页会显示源图标和应用列表，
设置里可以改源名称、源图标等全部服务端配置。管理密钥只存在设备钥匙串里。

- 源码：`client/ios/`（含 Xcode 工程，见 [client/ios/README.md](client/ios/README.md)）
- 安装包：[Releases](https://github.com/isSuperman/AltBridge/releases) 里的 `AltBridge-iOS-<版本>.ipa`
  （未签名，用 SideStore / AltStore / Gnoix 等自签工具重签安装）
- 也可以在客户端里一键把源添加到 SideStore / AltStore

## 仓库结构

```
AltBridge/
  server/              服务端（业务代码一份，Docker / Worker 两种部署共用）
    worker.js          业务主体（路由 / 缓存 / config 接口）
    admin.html         管理页（构建时打包进 src/admin.mjs）
    src/               source / ipa / mirrors / proxy / watch 等业务模块
    node/              Node 适配层：node-server.mjs（Docker 入口）、kv.mjs、worker-entry.mjs
    stubs/             Worker 构建用的 node:fs / child_process 打桩
    scripts/           bundle.sh（Worker 单文件）、build-node.sh（Node 单文件）
    package.json / wrangler.toml / gen-admin.mjs
  client/
    ios/               iOS 客户端（原生 UIKit）
  docker/              Dockerfile、docker-compose.yml、export-image.sh、start.sh
  .github/workflows/   GitHub Actions：构建 Docker 镜像 + iOS IPA
  docs/                开发笔记等文档
```

## 开发笔记

实现细节与踩坑记录见 [docs/development-notes.md](docs/development-notes.md)。
