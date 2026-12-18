#!/bin/sh
# 构建并导出镜像 tar，供离线导入到别的机器（群晖 / NAS / 无网环境）
#
# 用法：
#   docker/export-image.sh              # 构建 amd64 并导出 altbridge-amd64.tar
#   docker/export-image.sh arm64        # 构建 arm64（树莓派 / M 系列 Mac）
#   docker/export-image.sh both         # 两个架构都导出
#
# 群晖导入：套件中心 → Docker → 映像 → 新增 → 从文件添加 → 选 tar
# 命令行导入：docker load -i altbridge-amd64.tar

set -e
cd "$(dirname "$0")/.."

TARGET="${1:-amd64}"
NAME="altbridge"

build() {
  arch="$1"
  echo "==> 构建 linux/$arch ..."
  docker buildx build --platform "linux/$arch" -f docker/Dockerfile -t "$NAME:$arch" --load .
  echo "==> 导出 ${NAME}-${arch}.tar"
  docker save "$NAME:$arch" -o "${NAME}-${arch}.tar"
  ls -lh "${NAME}-${arch}.tar"
}

case "$TARGET" in
  both)
    build amd64
    build arm64
    ;;
  amd64|arm64)
    build "$TARGET"
    ;;
  *)
    echo "未知架构：$TARGET（可选 amd64 / arm64 / both）" >&2
    exit 1
    ;;
esac

echo
echo "完成。导入方法："
echo "  群晖 Docker 套件 → 映像 → 新增 → 从文件添加"
echo "  或命令行：docker load -i ${NAME}-${TARGET}.tar"
echo "  然后：docker run -d --name altbridge -p 8080:8080 -v altbridge-data:/data ${NAME}:${TARGET}"
