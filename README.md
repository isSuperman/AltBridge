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
```

## 构建与发布

| 产物 | 方式 | 触发 |
|---|---|---|
| Docker 镜像 tar | Muse 本地构建上传，或手动 Run workflow（`.github/workflows/build-docker.yml`，仅手动触发） | 正式版打 `server-v*` tag 后本地构建（不自动触发 Actions，避免重复构建和额度消耗）；快照手动 Run workflow 不填 tag；产物 `altbridge-server-<版本>-linux-amd64.tar` 上传到对应 Release |
| iOS IPA | GitHub Actions（`.github/workflows/build-ios-ipa.yml`） | `client/ios/**` 有改动自动构建；打 `ios-v*` tag 时把 `AltBridge-iOS-<版本>.ipa` 挂到 Release |

本地构建：

```bash
server/scripts/build-node.sh    # Node / Docker 单文件 → server/altbridge.mjs
server/scripts/bundle.sh        # Cloudflare Worker 单文件 → server/worker.bundle.js
docker build -f docker/Dockerfile -t altbridge .   # 在仓库根目录构建镜像
```

**注意两个脚本不能混用构建参数**：Worker 没有 `fs`，需要
`--alias:node:fs=./server/stubs/empty-fs.mjs`；Docker 版必须用**真实 fs**
（缓存要落盘），加了这个 alias 会报 `mkdirSync is not a function`。

## Cloudflare Worker（⏸️ 已搁置）

> 保留作存档。Cloudflare 免费的 50 子请求上限 / 每日 KV 额度会限制功能，
> 主线已换成 Docker 自托管。

```bash
server/scripts/bundle.sh     # → server/worker.bundle.js
```

绑定：KV 变量名 `CACHE`；环境变量 `ADMIN_KEY`、`GH_TOKEN`、`SOURCE_NAME`、`WATCH`。
上传后访问 `/` 是源，`/admin` 是管理页。

---

## 开发笔记

以下为实现细节与踩坑记录，部署使用不需要看。

## 图标策略（2026-12-14）

**只用仓库源码里的 `AppIcon.appiconset/*.png`，直接引用 raw.githubusercontent.com。**

每个仓库多 **1 个子请求**（git tree JSON），**0 CPU**，客户端自己去 raw 地址取图。

### 为什么不用 IPA 里的图标

Xcode 打包时会把图标转成 **CgBI**（Apple 私有 PNG：BGRA 通道序 + 预乘 alpha + 裸
deflate）。系统解码器不认，还原要解压 → 改像素 → 重压缩，实测 **70~170ms CPU**。
免费版 Worker 单次只有 **10ms**，在线做必然报 1102。

实测对比：

| 来源 | 格式 | 能否直接用 |
|---|---|---|
| 仓库源码 `AppIcon.appiconset` | 标准 PNG | ✅ |
| IPA 里打包的 | CgBI | ❌ 需转换 |

### 选择规则（`pickTreeIcon`）

1. 只要 `AppIcon.appiconset/*.png|jpg`
2. **剔除** mac 端 / 扩展 / 依赖目录：AltServer、AltBackup、AltDaemon、AltJIT、
   AltWidget、AltTests、Pods、Dependencies、`.appex|.app|.framework|.bundle`
3. 目录名与 App 同名者优先
4. 方向浅者优先
5. 偏好 100~300KB（够清晰又不拖慢客户端）

### 已知限制

- **altstoreio/AltStore 拿不到真图标**：默认分支 `marketplace` 里 10 个 AppIcon
  **全是 AltServer（macOS）和 AltBackup 的**，iOS 端图标不在仓库里 → 回退 owner 头像。
- 图标在 `Assets.car` 里、仓库又没有 xcassets 的项目，一律回退头像。


## 管理页（/admin）

打开 `http://<你的IP>:8080/admin`，输入 ADMIN_KEY 登录后直接操作。

界面分三组（顶部有状态条 + 胶囊导航，分组可折叠）：

**仓库**
| 操作 | 说明 |
|---|---|
| 添加 | 填 `owner/repo` 或直接粘贴 GitHub 地址 |
| ↑ / ↓ | 调整 App 在源里的显示顺序（单行，仓库名在左、按钮在右） |
| 删除 | 从配置里移除这个仓库 |
| 外部源 | 填别人做好的 apps.json 链接，原样合并 |
| 批量导入 / 导出 | 一行一个混合写，自动识别仓库 / 外部源 |

**源设置**
| 项 | 默认 | 说明 |
|---|---|---|
| 源名称 | `My Apps` | AltStore 里显示的标题 |
| 源图标 | 默认图标 | 留空用本站 `/icon.png`，或填图片链接 |
| 包含预发布 | 关 | 是否列出 beta / alpha |
| GitHub Token | 环境变量 | 页面填写/替换/清除，不回显 |
| 缓存刷新间隔 | 600 秒 | 30 秒 ~ 1 天 |
| GitHub 镜像 | 直连 | 可测速后再决定 |
| 备份 IPA | 关 | 有更新时后台下载到 `DATA_DIR/ipa-backups/<bundleId>/`，每个 App 保留最新 3 个版本；「查看已备份」可看列表（仅 Docker 版） |

**源地址**：显示 `http://<host>/`，粘贴到 SideStore 里。

密钥存在浏览器 localStorage，通过 `X-Admin-Key` 头发送，**不会出现在地址栏**。

改完自动保存并重建缓存，**不用手动刷新**。服务端换了新版本时，
页面顶部会出现「服务端已更新，点这里刷新页面」的提示（比对版本哈希）。

### 接口

```
GET  /config                                  查看（需 X-Admin-Key 头或 ?key=）
GET  /config?key=K&op=add|del|set&repo=a/b,c/d
GET  /config?key=K&op=exclude|unexclude&repo=a/b
GET  /config?key=K&op=up|down&repo=a/b        调顺序
POST /config  body={"watch":[...],"exclude":[...],"backup":true}   整体覆盖（管理页用这个）
GET  /backups                                  已备份的 IPA 列表（需 X-Admin-Key）
```

旧的 `/?ui` 页面已移除，`/?ui` 现在等同于主源。


## IPA 备份（Docker / Node 版）

管理页「源设置 → 备份 IPA」打开后，每次有更新（bundleIdentifier + version + buildVersion
之前没备份过）会在**后台**把最新版 IPA 下载到：

```
/data/ipa-backups/<bundleIdentifier>/
  ├── 1.2.0-4.ipa
  ├── 1.1.0-3.ipa        ← 只保留最新 3 个
  └── _meta.json         ← 版本列表（version / buildVersion / size / savedAt）
```

- **怎么触发**：主源构建（手动 `/refresh`、定时预热、配置变更重建）完成后，对每个 App
  调 `backupState()`；已有这个文件就跳过，没有就下载 → 写临时文件 → rename 落盘 → 更新 `_meta.json`
  → 删除超出 3 个的旧文件。全部通过 `ctx.waitUntil` 在后台跑，**不阻塞源输出**。
- **失败不影响业务**：下载超时（5 分钟）、磁盘满、权限错都只 `console.warn`，源照常输出。
- **镜像**：备份走管理页配的 GitHub 镜像（失败自动回退直连）。
- **Cloudflare Worker 版**：没有本地磁盘 → `isAvailable()` 返回 false，开关显示「仅 Docker 版可用」，后端跳过。
- 打开开关时如果主源缓存里已有 App，会立刻补备份一遍（不需要等下一次更新）。
- 接口：`GET /backups`（需 `X-Admin-Key`）返回 `{enabled, root, items:[{bundleIdentifier,name,versions,size,updatedAt}]}`。
- 管理页「备份」列表里每个 App 可展开看所有历史版本，每个版本可 **下载**
  （`GET /backup-file?bundle=<bundleId>&file=<file>.ipa`，需 `X-Admin-Key`；管理页用 fetch 转 blob 下载）
  或 **删除单个版本**（`POST /backups/delete-file` body `{bundle,file}`，同时更新 `_meta.json`；删完最后一个文件会把空目录一起删掉）。

## sha256

`versions[]` 里带 `sha256`（GitHub Release asset 的 `digest` 去掉 `sha256:` 前缀，不用下载就能拿到）。
客户端可用它校验；备份 IPA 时也用它：下载过程中流式计算 sha256，和 `versions[0].sha256` 对不上
就不落盘（`sha256 校验失败…` 会写进日志）。`_meta.json` 里每个备份文件也记了 `sha256`。

## 描述里的「来源」

每个 App 的描述末尾都会加一行来源，方便在客户端里看出它来自哪里：

- **自有仓库**：`来源：https://github.com/<owner>/<repo>`
- **外部源**：`来源：<外部源的 json 地址>`（在 `mergeFeeds` 合并时打戳，描述同样经过 `cleanMarkdown` 清洗）

同时写在 `localizedDescription`、每个 `versions[].localizedDescription`
（客户端「新版本」页显示的是它）和顶层字段 `sourceURL` 里。

## 更新日志格式整理（cleanMarkdown）

Release 正文是作者随手写的 Markdown，AltStore / SideStore 里经常显示成
`### 标题`、`> [!IMPORTANT]`、`---`、```` ```js ````、`<img>`、`![](...)` 这类原始符号。
`server/src/desc.mjs` 的 `cleanMarkdown()` 统一整理成好读的纯文本：

| 原始 | 处理后 |
|---|---|
| `## 标题` | `标题`（单独成行） |
| `- item` / `* item` / `1. item` | `• item` / `1. item`（保留层级缩进） |
| `**粗体**` `*斜体*` `` `代码` `` ~~删除~~ | 去掉符号，保留文字 |
| `[文字](url)` / `![alt](url)` | `文字` / `alt` |
| `> [!IMPORTANT] 标题` `> 正文` | 去掉 alert 标记和 `>`，保留正文 |
| `---` 分割线 | 去掉 |
| ```` ```lang ... ``` ```` | 去掉围栏，内容缩进两格保留 |
| `<img alt="x">` `<br>` `<details>` 等 | 按语义转文字 / 换行 |
| 表格 `| a | b |` | `a ｜ b`（去掉 `|---|` 分隔行） |
| 英文段落按 80 列折行 | 合并成一段（中文不动） |
| 转义 `\*` `\_` | 还原为 `*` `_` |

用于 `versionDescription`、`localizedDescription`（以及 `?plain=1` 的纯文本模式）。

## 镜像的使用范围

镜像（`config:proxy`）**只用于服务端自己拉 GitHub 时加速**：读 IPA 的 Info.plist、合成 .icon 图标、抓外部源 json、备份下载 IPA。

源里输出给客户端的地址**默认永远是 GitHub 原始地址**（`downloadURL` / `iconURL`），
所以换镜像不需要清缓存、不需要重建源，立即生效。

如果希望客户端也走镜像（比如网络不通的环境），在管理页打开 **「主源里也使用镜像地址」**
（`config:proxyInSource`）—— 此时 `iconURL` 会套镜像前缀，切换会重建一次源。

## 描述本地化（简体中文，可选开关）

很多仓库的 Release 正文是英文，或中英混杂。管理页「设置 → 描述本地化」可以开一个开关：

- **只翻「不是中文为主」的文本**（`cjkRatio < 0.4` 才翻；中文原文不动，省钱）
- 译文按 **原文 sha256 + 模型名** 缓存在 KV（`localize:<model>:<hash>`，30 天）——
  同一段正文只翻一次；换模型会自动重新翻译
- 翻译对象：`localizedDescription`（应用描述）、`versionDescription`、`versions[].localizedDescription`
- 用 **OpenAI 兼容**的 `/chat/completions` 接口：DeepSeek（`https://api.deepseek.com` / `deepseek-flash`，旧名 `deepseek-chat` 已于 2026-07 停用）、
  OpenAI（`https://api.openai.com/v1` / `gpt-4o-mini`）或任何兼容网关；配置存 KV `config:llm`
  （`{baseURL, model, apiKey}`），apiKey 不回传前端（只给 `apiKeySet` + 提示）
- 翻译失败不抛错：原文照常输出
- 单段超过 4000 字符会截断（截断后加 `…`）

模块：`server/src/localize.mjs`；`build()` 在合并外部源后调用 `localizeApps(apps, …)`。
开关是 `config:localize`（默认关），开关变化会触发一次源重建。

## 镜像列表 + 自动选择最快的镜像（Docker 版）

数据来自 [git.hiwiki.org 的「选择镜像源」](https://git.hiwiki.org/zh-CN/mirrors) 的公开数据：
`/data/mirror-speeds.json`（镜像清单 + 上游测速）和 `/data/mirror-lifecycle.json`（下线状态）。
注意：**必须带浏览器 UA + Referer**，否则 Cloudflare 返回加密的响应体（实测直接 curl 拿到的是乱码）。

- **抓列表**：每 12 小时最多一次（2 个请求），存 KV `mirrors:list`；失败保留旧列表。
- **轮换测速**：后台每 10 分钟测 `PROBE_BATCH=3` 个「最久没测」的镜像
  （Range 取某个 IPA 尾部 128KB，9s 超时），结果存 KV `mirrors:health`（`{ok,ms,checkedAt}`）。
  66 个镜像大约 3.7 小时轮一遍，非常轻。
- **自动选择**：管理页「设置 → GitHub 镜像加速 → 自动选择最快的镜像」开关（`config:autoProxy`）。
  每轮测完，在「最近 24h 测过且 ok」的镜像里选 ms 最低的；当前镜像为空/不可用/明显更慢（>50%）才切。
  切换只改配置，不清缓存、不重建源。
- **管理页**：「从列表选择」→ 底部弹层列出 66 个镜像（域名 · 网络 · 我们的测速 · 上游延迟），按我们的
  ms 排序，点「使用」即可切换；勾选自动选择后由系统按测速结果自动切。
- 接口：`GET /mirrors`（需 `X-Admin-Key`，`?refresh=1` 强制重新抓列表）。
- 模块：`server/src/mirrors.mjs`；定时任务在 `server/node/node-server.mjs` 的 `startMirrors()`。

## 缓存策略

写了三件配合起来的事，保证客户端几乎永远不用等：

| 机制 | 作用 |
|---|---|
| 主源缓存（默认 600 秒） | 没到期直接返回，0 次 GitHub 请求 |
| 单仓库缓存（1 小时） | 主源重建时，仓库数据直接从磁盘读，不访问网络 |
| 过期后 stale-while-revalidate | 缓存到期**不阻塞**：立刻返回旧数据（`x-source-cache: STALE`），后台重建 |
| 后台定时预热 | 每 30 秒检查，主源过期就自己调 `/refresh` 重建（Docker 版专属） |
| 请求超时 + 重试 | GitHub 请求 15s 超时、最多重试 2 次（5xx/429 才重试） |

响应头 `x-source-cache` 能看出这次走的哪条路：

| 值 | 含义 |
|---|---|
| `HIT` | 缓存命中，从磁盘读 |
| `STALE` | 缓存在过期了，返回旧数据同时在后台重建 |
| `MISS` | 没缓存，当场重建 |
| `REFRESH` | 带 `?refresh` 强制重建 |
| `PARTIAL` | （仅 CF 版）预算不够，结果不完整 |

**为什么之前会慢**：主源 10 分钟到期后，第一个请求要**同步重建**（实测三个仓库最坏 43 秒）；
而且 GitHub 请求当时没超时，单仓库能拖到 86 秒。现在这两个问题都没了。

---

## 外部源合并

在管理页「外部源」里填一个别人做好的 `apps.json` 链接（如
`https://raw.githubusercontent.com/ios151/One-releases/main/altsource.json`），
里面的 App 会**原样并进主源**，不做二次解析。

**为什么直接合并而不重构**：这些源本身就是标准 AltStore 格式，字段和我们输出的一致。
重新构建既费 CPU、费子请求，还可能因上游写法差异丢信息。

- 缓存：`feed:<url>`，10 分钟；失败缓存 2 分钟（避免反复打坏链接）
- 去重：`bundleIdentifier` 重复时保留先出现的（本地仓库优先于外部源）
- 单仓库预览 `/owner/repo` **不会**带外部源，避免串味

接口：

```
GET /config?op=feed-add&feed=<url 编码后的地址>
GET /config?op=feed-del&feed=<url 编码后的地址>
POST /config  body={"watch":[],"exclude":[],"feeds":[]}
```

### 坑：清缓存顺序
保存时要先清 `src:`/`repo:` → 重建 → **最后**才清过期的 `feed:`。
如果一起清，重建时会重新下载外部源，和并发请求互相干扰，
表现为「合并后只出现外部源的 App，本地仓库全丢了」。


## 批量导入 / 导出

管理页「批量导入 / 导出」区块，一行一个，可混着写：

```
# 我的源                      ← # 开头是注释，会跳过
altstoreio/AltStore            → 仓库
1. https://github.com/x/y      → 仓库（自动去掉编号/项目符号）
* SideStore/SideStore          → 仓库
git@github.com:foo/bar.git     → 仓库
a/b, c/d                       → 一行多个仓库
https://raw.githubusercontent.com/xxx/main/source.json  → 外部源
https://someone.workers.dev/   → 外部源（非 GitHub 的 http 地址）
```

**识别规则**（`server/src/parse.mjs`）：
1. 空行 / `#` / `//` 开头 → 跳过
2. `github.com/...` → 仓库（支持 releases/tree 等尾巴）
3. `owner/repo` 形式 → 仓库
4. gitlab/bitbucket/gitee/codeberg → 判为无效（不误当外部源）
5. 其它 http(s) → 外部源

**导入前会在输入框下方实时预览**「识别到 N 个仓库、M 个外部源」，
不用先点导入就知道拆得对不对。

- 默认**合并**导入，已存在的自动去重
- 勾选「替换现有配置」则先清空再导入
- 「导出当前配置」把现有列表填进输入框，可直接编辑后重新导入

接口：

```bash
POST /config  body={"text": "混合文本", "replace": false}
# 返回里带 imported: {repos, feeds, invalid}
```

## 其它修复

1. **`bundleIdentifier` 永远是 undefined** —— `readInfoPlist` 返回原始 `{data, appDir}`，
   要再走 `parsePlist`；且原本从 `versions[0]` 取，version 对象里没有这个字段。
2. **`plain=1` 没生效** —— 路由没读 `?plain`，缓存 key 没区分，`build` 也没接。
   现在 `src:<repos>::plain` 与 `src:<repos>:` 分开缓存，版本说明一起转纯文本。
3. **`/config` 清缓存漏了仓库缓存** —— 只删 `src:` 前缀，现在 `repo:` 也删。

## 踩过的坑

### 坑 1：50 个子请求上限
免费版 Worker 单次最多 50 个 subrequest。每个仓库单独缓存
（KV 键 `repo:<owner/repo>:<md|plain>:<prerelease>`，TTL 1 小时），
第一轮只读缓存（不花预算），第二轮串行构建未命中的。

### 坑 2：bundle 被打回 worker.js
`worker.js` 只应含 Worker 主体，顶部两行 import 必须在。
不要把 `worker.bundle.js` 覆盖回 `worker.js`（会 `Identifier already declared`）。

### 坑 3：bplist-parser 依赖 Node Buffer
Workers 没有 `Buffer`。库内部直接用 `toString('latin1')`、`readUInt8`、`readDoubleBE`、
`readFloatBE`、`readUInt64BE`，所以 `server/src/buffer.mjs` 提供精简 `Buf extends Uint8Array`，
解析前挂到 `globalThis.Buffer`。**报错特征：`xxx is not a function`** 就是少方法了。
另外它 `import fs from "node:fs"`，用 `--alias:node:fs=./server/stubs/empty-fs.mjs` 打桩。

### 坑 4：本地调试要看到真实异常
`buildApp` 里读 Info.plist 的 `catch` 会吞错，只表现为「没有 .ipa」，
排查时临时改成 `throw` 才能看到真正原因。

### 坑 5：改完一定要清 `src:` 缓存
Worker 部署后，KV 里旧的 `src:` 源缓存仍会返回**旧结果**（包括空的 iconURL），
容易误判成「没生效」。部署后跑一遍 `/refresh`，或手动删 `src:` 前缀的键。

### 坑 6：altstoreio/AltStore 的图标会选错
`marketplace` 分支里 10 个 `AppIcon.appiconset` 全是 AltServer 的。
曾用「扣 1000 分」的软排除，结果 294KB 的 AltServer 图标 +294 分后仍是 -706，
没到阈值被选中。**现在改成硬过滤：排除目录的候选直接不进候选集。**

## 部署

需要先在 Cloudflare 建一个 KV 命名空间，然后在 `wrangler.toml` 里绑定好：

```toml
name = "gh-source"
main = "worker.bundle.js"
compatibility_date = "2026-01-01"

[[kv_namespaces]]
binding = "CACHE"
id = "<你的 KV 命名空间 ID>"
```

需要的环境变量 / secret：

| 名称 | 类型 | 说明 |
|---|---|---|
| `ADMIN_KEY` | secret | 管理页登录密码，随便生成一串 |
| `GH_TOKEN` | secret | GitHub 只读 token，用来避开 60 次/小时的匿名限额 |
| `SOURCE_NAME` | text | 源名称，默认 `My Apps` |
| `WATCH` | text | 初始仓库列表（可选，运行时由管理页覆盖） |

```bash
wrangler secret put ADMIN_KEY
wrangler secret put GH_TOKEN
wrangler deploy
```

没有 `wrangler` 也可以用 Cloudflare API 直接上传：

```
PUT /accounts/<account_id>/workers/scripts/gh-source
  FormData: metadata(JSON) + worker.js(bundle)
```

> 上传时注意保留已有的 secret 绑定（用 `inherit`），否则会把 `ADMIN_KEY`/`GH_TOKEN` 冲掉。

