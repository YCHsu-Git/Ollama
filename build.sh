#!/usr/bin/env bash
# 以 Ollama 原始碼編譯 image，再疊上本專案的調校層。
# 用法：./build.sh [version] [repo]
#   version  Ollama 版本（例如 0.40.21）；省略則抓 GitHub 最新 release
#   repo     image 名稱，預設 superyc1121/ollama
# 環境變數：
#   OLLAMA_SKIP_BACKENDS  不編譯的 backend，預設 "vulkan mlx"（目標是 NVIDIA GPU，可大幅縮短編譯時間）
set -euo pipefail

VERSION="${1:-}"
REPO="${2:-superyc1121/ollama}"
SKIP="${OLLAMA_SKIP_BACKENDS:-vulkan mlx}"
cd "$(dirname "$0")"

if [ -z "$VERSION" ]; then
    VERSION=$(curl -fsSL https://api.github.com/repos/ollama/ollama/releases/latest \
        | sed -n 's/.*"tag_name": *"v\{0,1\}\([^"]*\)".*/\1/p')
    [ -n "$VERSION" ] || { echo "無法取得 Ollama 最新版本" >&2; exit 1; }
fi
echo "Ollama 版本：$VERSION"

docker info >/dev/null 2>&1 || { echo "Docker daemon 未啟動，請先啟動 Docker" >&2; exit 1; }

# 取得原始碼（關閉 autocrlf，避免在 Windows 上被轉成 CRLF 而破壞 Linux 內的 build）
SRC=.ollama-src
rm -rf "$SRC"
git -c core.autocrlf=false clone --depth 1 --branch "v${VERSION}" https://github.com/ollama/ollama.git "$SRC"

# 從 upstream Dockerfile 的組裝階段移除不需要的 backend；BuildKit 只會建置被引用的 stage
for b in $SKIP; do
    case "$b" in
        mlx) pat='mlx' ;;
        *)   pat="llama-server-$b" ;;
    esac
    sed -i -E "/^COPY --from=${pat}[[:space:]]/d" "$SRC/Dockerfile"
    if grep -qE "^COPY --from=${pat}[[:space:]]" "$SRC/Dockerfile"; then
        echo "無法從 upstream Dockerfile 移除 backend：$b" >&2
        exit 1
    fi
done

docker build -t "ollama-src:${VERSION}" "$SRC"
docker build \
    --build-arg "BASE_IMAGE=ollama-src:${VERSION}" \
    -t "${REPO}:latest" -t "${REPO}:${VERSION}" .

echo "完成：${REPO}:latest / ${REPO}:${VERSION}"
