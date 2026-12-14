# AltBridge — GitHub Release → AltStore/SideStore 源

把 GitHub 仓库的 Release 转成 AltStore / SideStore 可直接添加的应用源，跑在 Cloudflare Workers 上。

> 仓库曾用名 `gh-source`，线上 Worker 名称仍是 `gh-source`（改名会导致已有部署失效）。

## 目录

```
appsource/
  worker.js            Worker 主体（路由 / 缓存 / config 接口）
  src/source.mjs       buildApp / buildSource
  src/icon.mjs         图标：仓库源码 AppIcon → owner 头像
  src/ipa.mjs          远程 IPA 精准读取（ZIP 中央目录 + Range）
  src/bplist.mjs       plist 解析封装
  src/buffer.mjs       Workers 用的精简 Buffer（见「坑 3」）
  src/desc.mjs         Markdown / 纯文本描述处理
  src/watch.mjs        WATCH / EXCLUDE 列表读写
  stubs/empty-fs.mjs   bplist-parser 的 node:fs 打桩
  bundle.sh            打包成单文件 worker.bundle.js
```

## 构建

```bash
cd appsource && ./bundle.sh     # → worker.bundle.js（约 43KB）
```

Cloudflare 只能上传单文件 ESM，所以用 esbuild 打成单文件。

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

打开 `https://<worker>/admin`，输入 ADMIN_KEY 登录，然后直接在网页上：

| 操作 | 说明 |
|---|---|
| 添加 | 填 `owner/repo` 或直接粘贴 GitHub 地址 |
| 上移 / 下移 | 调整 App 在源里的显示顺序 |
| 隐藏 / 显示 | 从源里去掉但不删记录（对应 exclude） |
| 删除 | 从列表里彻底移除 |
| 实时编辑 | 改完自动保存，同时清 `src:` 和 `repo:` 缓存 |

密钥存在浏览器 localStorage，通过 `X-Admin-Key` 头发送，**不会出现在地址栏**。

### 接口

```
GET  /config                                  查看（需 X-Admin-Key 头或 ?key=）
GET  /config?key=K&op=add|del|set&repo=a/b,c/d
GET  /config?key=K&op=exclude|unexclude&repo=a/b
GET  /config?key=K&op=up|down&repo=a/b        调顺序
POST /config  body={"watch":[...],"exclude":[...]}   整体覆盖（管理页用这个）
```

旧的 `/?ui` 页面已移除，`/?ui` 现在等同于主源。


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

**识别规则**（`src/parse.mjs`）：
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
`readFloatBE`、`readUInt64BE`，所以 `src/buffer.mjs` 提供精简 `Buf extends Uint8Array`，
解析前挂到 `globalThis.Buffer`。**报错特征：`xxx is not a function`** 就是少方法了。
另外它 `import fs from "node:fs"`，用 `--alias:node:fs=./stubs/empty-fs.mjs` 打桩。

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

