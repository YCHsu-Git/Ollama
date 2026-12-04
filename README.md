# Ollama Docker（RTX 5060 Ti 16G + RTX 3060 8G）

## 前置需求
- NVIDIA 驅動 ≥ 570（5060 Ti 為 Blackwell，需 CUDA 12.8+）
- Windows：Docker Desktop（WSL2 後端，已啟用 GPU 支援）；Linux：nvidia-container-toolkit

## 使用
```powershell
docker compose up -d --build
docker compose logs -f ollama        # 確認兩張 GPU 皆被偵測
docker exec -it ollama ollama run qwen3:14b
curl http://localhost:11434/api/tags
```
只建 image：`docker build -t ollama-dualgpu .`

## 自動追蹤最新版 Ollama 並推送 Docker Hub
[.github/workflows/build.yml](.github/workflows/build.yml) 每 6 小時檢查 `ollama/ollama` 最新正式版，有新版（或手動觸發、push 到 main）就重新建置並推送 `superyc1121/ollama:latest` 與 `superyc1121/ollama:<版本>`。

一次性設定 GitHub Secrets（Docker Hub Access Token 需 Read & Write 權限）：
```powershell
gh secret set DOCKERHUB_USERNAME -R YCHsu-Git/Ollama -b "superyc1121"
gh secret set DOCKERHUB_TOKEN -R YCHsu-Git/Ollama      # 互動貼上 token
gh workflow run build.yml -R YCHsu-Git/Ollama           # 立即手動跑一次
```

## 以 Ollama 原始碼編譯並推送到 Docker Hub（superyc1121/ollama）
image 不再以 `ollama/ollama` 為基底，而是 clone Ollama 原始碼（`.ollama-src/`）、用 upstream 的 Dockerfile 編譯，再疊上本專案的調校層。
預設略過 Vulkan、MLX backend（只保留 CPU + CUDA 12/13），可用 `OLLAMA_SKIP_BACKENDS` 調整。完整編譯耗時很長（數十分鐘以上）且需要數十 GB 磁碟。
```bash
./build.sh                          # 只在本機編譯最新版 → superyc1121/ollama:latest / :<version>
./build.sh 0.40.21                  # 指定 Ollama 版本
./push.sh                           # 登入 → 編譯最新版 → push :latest 與 :<version>
./push.sh 0.40.21                   # 指定版本
```
**CUDA 算力架構**：預設只編譯 `86;120`（RTX 3060 = sm_86、RTX 5060 Ti = sm_120），即 `-DCMAKE_CUDA_ARCHITECTURES=86;120`，套用到 CUDA 12 與 13 兩個 backend。upstream 預設會編譯 10 幾種架構，這是縮短編譯時間最有效的一項。
```bash
OLLAMA_CUDA_ARCHS="89" ./build.sh   # 換成其他顯卡（例如 RTX 4090 = 89）
OLLAMA_CUDA_ARCHS="" ./build.sh     # 空字串 = 使用 upstream 完整架構清單
```
換顯卡後若沒對應的架構，CUDA backend 會無法使用該張卡，需用正確的值重新 build。

**CPU 指令集最佳化**：預設 Ollama 會編譯多種 CPU 變體（AVX、AVX2、AVX512…）以求相容。只在單一機器上跑時，可用 `OLLAMA_CPU_NATIVE=1 ./build.sh` 改成只編譯一個針對本機 CPU 的版本（`-DGGML_CPU_ALL_VARIANTS=OFF -DGGML_NATIVE=ON`）。注意：
- 優化對象是「執行 `docker build` 的機器」，image 換到較舊的 CPU 上會 `illegal instruction`；GitHub Actions 不啟用此選項。
- 主要時間花在 CUDA backend，這個選項只省 CPU 變體的編譯時間，對 GPU 推論速度沒有影響，只影響 CPU / 部分卸載的層。

若只想快速套用調校層（不從原始碼編譯）：`docker build -t superyc1121/ollama:latest .`（預設以 `ollama/ollama:latest` 為基底，可用 `--build-arg BASE_IMAGE=...` 覆蓋）。

## 直接使用已發佈的 image（不需 build）
```powershell
docker run -d --name ollama --gpus all -p 11434:11434 -v ollama_data:/root/.ollama --env-file .env superyc1121/ollama:latest
```

## 調校重點（皆在 [.env](.env)）
| 參數 | 說明 |
|---|---|
| `OLLAMA_FLASH_ATTENTION=1` + `OLLAMA_KV_CACHE_TYPE=q8_0` | KV cache 體積減半，可放更大 context |
| `OLLAMA_SCHED_SPREAD=0` | ≤16G 的模型只放 5060 Ti（較快）；超過才自動跨兩卡 |
| `OLLAMA_GPU_OVERHEAD` | 每卡預留 VRAM，避免 OOM |
| `OLLAMA_NUM_PARALLEL` / `OLLAMA_CONTEXT_LENGTH` | 並行與 context 越大越吃 VRAM |

## 模型選擇建議
- 單卡 5060 Ti（≤ ~14G）：14B Q4（如 `qwen3:14b`、`gemma3:12b`）
- 跨兩卡（≤ ~22G）：27–32B Q4（如 `qwen3:32b`、`gemma3:27b`），跨卡因 PCIe 傳輸會較單卡慢
- 3060 8G 單獨可跑 7–8B；可用 `CUDA_VISIBLE_DEVICES` 跑第二個容器專供小模型

驗證：`docker exec ollama ollama ps` 的 PROCESSOR 欄應為 `100% GPU`。
