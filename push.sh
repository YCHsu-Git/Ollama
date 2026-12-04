#!/usr/bin/env bash
# 用法：./push.sh [version] [repo]
#   以 Ollama 原始碼編譯（見 build.sh）後，推送 :latest 與 :<version> 到 Docker Hub
set -euo pipefail

VERSION="${1:-}"
REPO="${2:-superyc1121/ollama}"
cd "$(dirname "$0")"

docker info >/dev/null 2>&1 || { echo "Docker daemon 未啟動，請先啟動 Docker" >&2; exit 1; }

# 優先使用環境變數 DOCKER_PAT（Docker Hub Access Token）免互動登入；否則走互動式登入
if [ -n "${DOCKER_PAT:-}" ]; then
    echo "$DOCKER_PAT" | docker login -u superyc1121 --password-stdin
else
    docker login
fi

./build.sh "$VERSION" "$REPO"

# 未指定版本時，build.sh 會抓最新版；從它 clone 的原始碼取得實際版本以推送對應 tag
VERSION=$(git -C .ollama-src describe --tags | sed 's/^v//')

docker push "${REPO}:${VERSION}"
docker push "${REPO}:latest"

echo "完成：docker pull ${REPO}:${VERSION}"
