#!/bin/bash
set -e

echo "[coder-main] Serving ${CODER_MAIN_MODEL} on port 8001..."

exec vllm serve "${CODER_MAIN_MODEL}" \
    --host 0.0.0.0 \
    --port 8001 \
    --tensor-parallel-size 1 \
    --gpu-memory-utilization 0.85 \
    --max-model-len 131072 \
    --load-format safetensors \
    --kv-cache-dtype fp8 \
    --enable-prefix-caching \
    --compilation-config '{"level": 3}' \
    --enable-auto-tool-choice \
    --tool-call-parser hermes \
    --api-key "${VLLM_API_KEY}"
