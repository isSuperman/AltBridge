#!/usr/bin/env python3
"""把构建产物上传到 GitHub Release 附件。

用法：python3 upload_release.py <文件> [tag]
不传 tag 时用 CIRCLE_TAG；都没有就用 docker-<日期时间>（快照构建）。

只依赖标准库，在 CircleCI 的 cimg/base 镜像里直接能跑。
"""

import json
import os
import sys
import urllib.error
import urllib.request
from datetime import datetime

TOKEN = os.environ.get("GITHUB_TOKEN", "")
USER = os.environ.get("CIRCLE_PROJECT_USERNAME", "")
REPO = os.environ.get("CIRCLE_PROJECT_REPONAME", "")
API = "https://api.github.com"
UPLOAD = "https://uploads.github.com"


def request(url, method="GET", data=None, headers=None, raw=False):
    h = {"Authorization": f"bearer {TOKEN}", "Accept": "application/vnd.github+json"}
    if headers:
        h.update(headers)
    req = urllib.request.Request(url, data=data, headers=h, method=method)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            body = r.read()
            return r.status, (body if raw else json.loads(body or b"{}"))
    except urllib.error.HTTPError as e:
        body = e.read()
        try:
            return e.code, json.loads(body or b"{}")
        except Exception:
            return e.code, {"message": body.decode("utf-8", "replace")[:300]}


def main():
    if not TOKEN:
        sys.exit("缺少 GITHUB_TOKEN")
    if len(sys.argv) < 2:
        sys.exit("用法：upload_release.py <文件> [tag]")

    path = sys.argv[1]
    tag = sys.argv[2] if len(sys.argv) > 2 else os.environ.get("CIRCLE_TAG", "")
    if not tag:
        tag = "docker-" + datetime.now().strftime("%Y%m%d-%H%M")
    asset = os.path.basename(path)

    base = f"{API}/repos/{USER}/{REPO}"

    # 1) 找已有 Release
    code, rel = request(f"{base}/releases/tags/{tag}")
    rel_id = rel.get("id") if code == 200 else None

    # 2) 没有就创建
    if not rel_id:
        print(f"创建 Release {tag}")
        code, rel = request(
            f"{base}/releases",
            method="POST",
            data=json.dumps(
                {
                    "tag_name": tag,
                    "name": (f"AltBridge Server v{tag[len('server-v'):]}（Docker）"
                             if tag.startswith("server-v")
                             else f"AltBridge Server Docker 快照 {tag[len('docker-'):]}"),
                    "body": "AltBridge 服务端 Docker 镜像（linux/amd64）。\n\n"
                    f"附件 `{asset}`。群晖导入：Docker 套件 → 映像 → 新增 → 从文件添加 → 选 tar。\n"
                    f"命令行：`docker load -i {asset}`，然后 "
                    "`docker run -d --name altbridge -p 8080:8080 -v altbridge-data:/data altbridge-server:latest`",
                }
            ).encode(),
            headers={"Content-Type": "application/json"},
        )
        rel_id = rel.get("id")
        if not rel_id:
            sys.exit(f"创建 Release 失败：{rel.get('message') or rel}")

    # 3) 删除同名旧附件（重复构建时覆盖）
    code, assets = request(f"{base}/releases/{rel_id}/assets")
    for a in assets if isinstance(assets, list) else []:
        if a.get("name") == asset:
            request(f"{base}/releases/assets/{a['id']}", method="DELETE")
            print(f"删除旧附件 id={a['id']}")

    # 4) 上传
    size = os.path.getsize(path)
    print(f"上传 {asset} ({size} 字节) → Release {tag}")
    with open(path, "rb") as f:
        body = f.read()
    code, res = request(
        f"{UPLOAD}/repos/{USER}/{REPO}/releases/{rel_id}/assets?name={asset}",
        method="POST",
        data=body,
        headers={"Content-Type": "application/octet-stream"},
    )
    if code >= 300:
        sys.exit(f"上传失败：{res.get('message') or res}")
    print("上传完成:", res.get("browser_download_url"))


if __name__ == "__main__":
    main()
