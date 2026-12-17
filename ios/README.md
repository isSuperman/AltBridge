# AltBridge iOS 客户端

[AltBridge](https://github.com/isSuperman/AltBridge) 的原生 iOS 管理端。AltBridge 服务端把
GitHub Release 转成 AltStore / SideStore 应用源，这个 App 让你在手机上完成网页管理页的全部工作，
外加一个应用源浏览器。

- **应用**：浏览源里的全部应用，搜索、排序，看版本历史、大小、SHA256，复制下载链接，
  一键把源添加到 SideStore / AltStore
- **仓库**：添加 / 隐藏 / 排序 / 删除 GitHub 仓库，管理外部源，批量导入导出
- **备份**：查看服务器上备份的 IPA，下载分享、删除单个版本或整组
- **设置**：源名称、预发布、缓存间隔、GitHub Token、镜像列表与测速、自动选最快镜像、
  备份开关、描述本地化（LLM 配置），和网页管理页一一对应

界面按 Apple HIG 用原生 UIKit 写的：大标题、inset grouped 列表、SF Symbols、系统材质、
语义色，深色模式和动态字体自动适配。最低 iOS 16，iPhone / iPad 通用。

## 安装 IPA

`AltBridge.ipa` 是 ad-hoc 签名的未上架包，用你平时的方式重签安装即可：

- **SideStore / AltStore**：把 IPA 导入后安装
- **Gnoix 等端内自签**：直接导入 IPA 签名安装
- 免费 Apple ID 签名 7 天过期，记得续签

## 连接服务器

首次打开会让你填：

- **服务器地址**：你的 AltBridge 地址，如 `http://192.168.1.10:8080`（只填 IP:端口也行，会自动补 http）
- **管理密钥**：Docker 首次启动日志里打印的密钥，或数据目录 `admin.key` 文件里的内容

密钥只存在设备钥匙串里，请求时走 `X-Admin-Key` 头，不进 URL。没服务器也可以点
「先逛逛演示数据」看界面。

因为服务器常部署在局域网 http 地址上，App 申请了本地网络权限并允许明文连接
（`NSAllowsArbitraryLoads`），这是自托管场景的必要取舍。

## 自己构建

三种方式，产物都是未签名 / ad-hoc 的 IPA：

### 1. Xcode（Mac）

先还原图标（仓库里图标以 base64 文本存放）：

```sh
bash ./scripts/restore-icons.sh
```

然后打开 `AltBridge.xcodeproj`，选自己的签名团队，直接 Run 或 Archive。
工程是纯 Objective-C + UIKit，无第三方依赖。

### 2. GitHub Actions（无 Mac）

把这个目录推到 GitHub 仓库，在 Actions 页手动运行 **Build IPA**，
或打一个 `v*` tag，产物在 workflow 的 Artifacts 里。

### 3. Linux 交叉编译

需要 clang、`ld64.lld`、一个 iPhoneOS SDK 和 `ldid`：

```sh
SDK=/path/to/iPhoneOS16.5.sdk ./build-ipa.sh
# -> build/AltBridge.ipa
```

## 结构

```
AltBridge/
  ABAPIClient        服务端接口封装（/、/config、/backups、/mirrors、/proxy-test…）
  ABModels           源 / 配置 / 备份 / 镜像的数据模型
  ABStore            服务器地址 + 钥匙串里的管理密钥
  ABBrowseViewController     应用页
  ABAppDetailViewController  应用详情
  ABReposViewController      仓库页（含批量导入）
  ABBackupsViewController    备份页
  ABSettingsViewController   设置页
  ABMirrorsViewController    镜像列表
  ABConnectViewController    连接页
  ABTheme / ABComponents     视觉规范与复用单元格
```

接口与服务端 `worker.js` 对齐：配置走 `GET/POST /config` 整体提交（和网页管理页相同），
源走 `GET /` 与 `GET /refresh`，备份走 `/backups` 系列，镜像走 `/mirrors` 与 `/proxy-test`。
