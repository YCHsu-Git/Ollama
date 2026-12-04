#!/usr/bin/env bash
# 以 Ollama 原始碼編譯 image，再疊上本專案的調校層。
# 用法：./build.sh [version] [repo]
#   version  Ollama 版本（例如 0.40.21）；省略則抓 GitHub 最新 release
#   repo     image 名稱，預設 superyc1121/ollama
# 環境變數：
#   OLLAMA_SKIP_BACKENDS  不編譯的 backend，預設 "vulkan mlx"（目標是 NVIDIA GPU，可大幅縮短編譯時間）
#   OLLAMA_CUDA_ARCHS     CUDA 算力架構（分號分隔），預設 "86;120"（RTX 3060 = sm_86、RTX 5060 Ti = sm_120）
#                         只編譯指定架構可大幅縮短 CUDA backend 的編譯時間；設為空字串則使用 upstream 預設的完整清單。
#                         若之後換成其他世代的顯卡，需用對應的值重新 build（例如 RTX 4090 = 89）
#   OLLAMA_CPU_NATIVE     設為 1 時，CPU backend 關閉 GGML_CPU_ALL_VARIANTS、改用 GGML_NATIVE（-march=native）
#                         只針對「執行 docker build 的這台機器」的 CPU 最佳化；產出的 image 只能在同款/更新的 CPU 上跑，
#                         不要用在 CI（runner 的 CPU 與你的機器不同，會出現 illegal instruction）
set -euo pipefail

VERSION="${1:-}"
REPO="${2:-superyc1121/ollama}"
SKIP="${OLLAMA_SKIP_BACKENDS:-vulkan mlx}"
CUDA_ARCHS="${OLLAMA_CUDA_ARCHS-86;120}"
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

if [ -n "$CUDA_ARCHS" ]; then
    case "$CUDA_ARCHS" in
        *[!0-9a-z\;-]*) echo "OLLAMA_CUDA_ARCHS 格式錯誤：$CUDA_ARCHS" >&2; exit 1 ;;
    esac
    echo "CUDA 架構：$CUDA_ARCHS"
    sed -i -E 's#(--preset llama_cuda_v1[23]_linux) \\$#\1 '"'-DCMAKE_CUDA_ARCHITECTURES=${CUDA_ARCHS}'"' \\#' "$SRC/Dockerfile"
    if [ "$(grep -c "CMAKE_CUDA_ARCHITECTURES=${CUDA_ARCHS}" "$SRC/Dockerfile")" != 2 ]; then
        echo "無法修改 upstream Dockerfile 的 CUDA preset" >&2
        exit 1
    fi
fi

if [ "${OLLAMA_CPU_NATIVE:-0}" = "1" ]; then
    echo "CPU backend：GGML_CPU_ALL_VARIANTS=OFF、GGML_NATIVE=ON（針對本機 CPU 最佳化）"
    sed -i 's|--preset cpu \\$|--preset cpu -DGGML_CPU_ALL_VARIANTS=OFF -DGGML_NATIVE=ON \\|' "$SRC/Dockerfile"
    grep -q 'GGML_NATIVE=ON' "$SRC/Dockerfile" || { echo "無法修改 upstream Dockerfile 的 CPU preset" >&2; exit 1; }
fi

docker build -t "ollama-src:${VERSION}" "$SRC"
docker build \
    --build-arg "BASE_IMAGE=ollama-src:${VERSION}" \
    -t "${REPO}:latest" -t "${REPO}:${VERSION}" .

echo "完成：${REPO}:latest / ${REPO}:${VERSION}"
