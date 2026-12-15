#!/bin/sh
# 把 worker.js + src/*.mjs + bplist-parser 打成一个单文件 ESM（Cloudflare Worker 只能上传单文件）
#
# 用法：cd appsource && ./bundle.sh
# 产物：worker.bundle.js
#
# 注意：worker.js 本身只含 Worker 主体，顶部两行 import 必须保留；
# 不要手工把 worker.bundle.js 的内容覆盖回 worker.js（会导致重复声明）。
set -e
cd "$(dirname "$0")"

# bplist-parser 是 CommonJS，用 esbuild 的 resolve 直接打进去
esbuild worker.js \
  --bundle \
  --format=esm \
  --platform=neutral \
  --target=es2022 \
  --main-fields=module,main \
  --alias:node:fs=./stubs/empty-fs.mjs \
  --alias:node:child_process=./stubs/empty-child_process.mjs \
  --define:process.env.NODE_ENV='"production"' \
  --outfile=worker.bundle.js \
  --log-level=warning

wc -c worker.bundle.js
