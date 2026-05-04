#!/bin/bash
set -e

echo "[coder-main] Serving ${CODER_MAIN_MODEL} on port 8001..."

exec vllm serve "${CODER_MAIN_MODEL}" \
    --host 0.0.0.0 \
    --port 8001 \
    --tensor-parallel-size 2 \
    --gpu-memory-utilization 0.60 \
    --max-model-len 131072 \
    --load-format safetensors \
    --kv-cache-dtype fp8 \
    --enable-prefix-caching \
    --enable-auto-tool-choice \
    --tool-call-parser qwen3_xml \
    --api-key "${VLLM_API_KEY}"
