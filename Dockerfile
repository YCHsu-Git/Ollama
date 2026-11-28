ARG OLLAMA_VERSION=latest
FROM ollama/ollama:${OLLAMA_VERSION}

# 針對 RTX 5060 Ti 16G + RTX 3060 8G 的預設調校（可由 docker-compose / .env 覆蓋）
ENV OLLAMA_HOST=0.0.0.0:11434 \
    NVIDIA_VISIBLE_DEVICES=all \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility \
    CUDA_DEVICE_ORDER=PCI_BUS_ID \
    OLLAMA_FLASH_ATTENTION=1 \
    OLLAMA_KV_CACHE_TYPE=q8_0 \
    OLLAMA_CONTEXT_LENGTH=8192 \
    OLLAMA_NUM_PARALLEL=2 \
    OLLAMA_MAX_LOADED_MODELS=2 \
    OLLAMA_MAX_QUEUE=256 \
    OLLAMA_KEEP_ALIVE=30m \
    OLLAMA_SCHED_SPREAD=0 \
    OLLAMA_GPU_OVERHEAD=536870912 \
    OLLAMA_LOAD_TIMEOUT=10m

COPY entrypoint.sh /entrypoint.sh
RUN sed -i 's/\r$//' /entrypoint.sh && chmod +x /entrypoint.sh

EXPOSE 11434
VOLUME ["/root/.ollama"]

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=5 \
    CMD ollama list >/dev/null 2>&1 || exit 1

ENTRYPOINT ["/entrypoint.sh"]
