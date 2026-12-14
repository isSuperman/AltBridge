#!/bin/sh
# 容器入口脚本 — 不依赖 PATH
#
# 有的环境（群晖 GUI 创建容器时）会把 PATH 覆盖成空或者别的值，
# 导致 exec "node" 找不到可执行文件。这里直接用绝对路径调用 node。
set -e

NODE=/usr/local/bin/node
if [ ! -x "$NODE" ]; then
  # 兜底：在常见位置找一下
  for p in /usr/local/bin/node /usr/bin/node /bin/node; do
    [ -x "$p" ] && NODE="$p" && break
  done
fi

if [ ! -x "$NODE" ]; then
  echo "找不到 node 可执行文件，尝试位置：/usr/local/bin/node" >&2
  exit 127
fi

exec "$NODE" /app/altbridge.mjs "$@"
