#!/bin/bash
set -e

echo "[automator] Serving ${AUTOMATOR_MODEL} on port 8001..."

exec vllm serve "${AUTOMATOR_MODEL}" \
    --host 0.0.0.0 \
    --port 8001 \
    --tensor-parallel-size 1 \
    --gpu-memory-utilization 0.75 \
    --max-model-len 131072 \
    --load-format safetensors \
    --kv-cache-dtype fp8 \
    --enable-prefix-caching \
    --compilation-config '{"level": 3}' \
    --enable-auto-tool-choice \
    --tool-call-parser qwen3_xml \
    --api-key "${VLLM_API_KEY}"
