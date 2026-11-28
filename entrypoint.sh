#!/bin/sh
# 啟動 ollama serve，並可透過 OLLAMA_PRELOAD="qwen3:14b gemma3:12b" 自動下載模型
set -e

ollama serve &
SERVER_PID=$!

if [ -n "$OLLAMA_PRELOAD" ]; then
    until ollama list >/dev/null 2>&1; do sleep 1; done
    for m in $OLLAMA_PRELOAD; do
        echo "Pulling $m ..."
        ollama pull "$m" || echo "WARN: pull $m failed"
    done
fi

trap 'kill -TERM $SERVER_PID' TERM INT
wait $SERVER_PID
