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

## 推送到 Docker Hub（superyc1121/ollama）
```powershell
.\push.ps1                 # 登入 → build → push :latest
.\push.ps1 -Tag v1         # 指定 tag
```
或手動：
```powershell
docker login
docker build -t superyc1121/ollama:latest .
docker push superyc1121/ollama:latest
```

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
