#!/bin/bash
set -e

echo "[coder-small] Serving ${CODER_SMALL_MODEL} on port 8002..."

exec vllm serve "${CODER_SMALL_MODEL}" \
    --host 0.0.0.0 \
    --port 8002 \
    --tensor-parallel-size 1 \
    --gpu-memory-utilization 0.06 \
    --max-model-len 16384 \
    --load-format safetensors \
    --kv-cache-dtype fp8 \
    --enable-prefix-caching \
    --compilation-config '{"level": 3}' \
    --enable-auto-tool-choice \
    --tool-call-parser hermes \
    --api-key "${VLLM_API_KEY}"
