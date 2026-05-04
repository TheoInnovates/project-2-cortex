#!/usr/bin/env python3
"""
Benchmark all three Cortex vLLM endpoints.

Metrics per model (averaged over N_RUNS):
  - TTFT   : time to first token (ms)
  - Total  : full response latency (ms)
  - Tokens : output token count
  - TPS    : output tokens / total latency (tok/s)
"""

import json
import os
import statistics
import time
import httpx

# ── Config ────────────────────────────────────────────────────────────────────
N_RUNS = 3   # runs per prompt per model (results averaged)
MAX_TOKENS = 512

ENDPOINTS = {
    "coder-main  (32B)": {
        "base": "http://192.168.100.10:8001/v1",
        "model": "Qwen/Qwen2.5-Coder-32B-Instruct",
    },
    "coder-small ( 7B)": {
        "base": "http://192.168.100.10:8002/v1",
        "model": "Qwen/Qwen2.5-Coder-7B-Instruct",
    },
    "automator   (32B)": {
        "base": "http://192.168.100.11:8001/v1",
        "model": "Qwen/Qwen3-32B-AWQ",
    },
}

PROMPTS = [
    {
        "name": "short-code",
        "messages": [{"role": "user", "content": "Write a Python function that checks if a number is prime."}],
    },
    {
        "name": "medium-explain",
        "messages": [{"role": "user", "content": "Explain the difference between TCP and UDP in 3 paragraphs, with examples."}],
    },
    {
        "name": "long-refactor",
        "messages": [
            {"role": "user", "content": (
                "Refactor this code to be more Pythonic and add type hints:\n\n"
                "def process(items):\n"
                "    result = []\n"
                "    for i in range(len(items)):\n"
                "        if items[i] % 2 == 0:\n"
                "            result.append(items[i] * 2)\n"
                "        else:\n"
                "            result.append(items[i] + 1)\n"
                "    return result\n\n"
                "Also write 5 unit tests using pytest."
            )},
        ],
    },
]

API_KEY = os.environ.get("VLLM_API_KEY", "")

# ── Helpers ───────────────────────────────────────────────────────────────────

def stream_completion(base: str, model: str, messages: list) -> dict:
    """Stream a chat completion and return timing + token stats."""
    url = f"{base}/chat/completions"
    payload = {
        "model": model,
        "messages": messages,
        "max_tokens": MAX_TOKENS,
        "stream": True,
        "stream_options": {"include_usage": True},
    }
    headers = {"Authorization": f"Bearer {API_KEY}", "Content-Type": "application/json"}

    t0 = time.perf_counter()
    ttft = None
    output_tokens = 0

    with httpx.Client(timeout=120) as client:
        with client.stream("POST", url, json=payload, headers=headers) as resp:
            resp.raise_for_status()
            for line in resp.iter_lines():
                if not line.startswith("data:"):
                    continue
                chunk = line[5:].strip()
                if chunk == "[DONE]":
                    break
                data = json.loads(chunk)
                if ttft is None:
                    ttft = (time.perf_counter() - t0) * 1000
                # accumulate usage if provided in final chunk
                if data.get("usage"):
                    output_tokens = data["usage"].get("completion_tokens", output_tokens)
                else:
                    # count delta tokens as fallback
                    for choice in data.get("choices", []):
                        if choice.get("delta", {}).get("content"):
                            output_tokens += 1

    total = (time.perf_counter() - t0) * 1000
    return {"ttft_ms": ttft or 0, "total_ms": total, "tokens": output_tokens}


def run_benchmark(name: str, cfg: dict, prompt: dict) -> dict:
    ttfts, totals, tokens_list = [], [], []
    for run in range(N_RUNS):
        try:
            r = stream_completion(cfg["base"], cfg["model"], prompt["messages"])
            ttfts.append(r["ttft_ms"])
            totals.append(r["total_ms"])
            tokens_list.append(r["tokens"])
        except Exception as e:
            print(f"    [run {run+1} ERROR] {e}")
    if not totals:
        return {"ttft_ms": None, "total_ms": None, "tps": None, "tokens": None}
    avg_tokens = statistics.mean(tokens_list)
    avg_total  = statistics.mean(totals)
    return {
        "ttft_ms":  statistics.mean(ttfts),
        "total_ms": avg_total,
        "tokens":   avg_tokens,
        "tps":      (avg_tokens / avg_total * 1000) if avg_total else 0,
    }

# ── Main ──────────────────────────────────────────────────────────────────────

def fmt(v, unit="", precision=1):
    return f"{v:.{precision}f}{unit}" if v is not None else "ERROR"

def main():
    print(f"\n{'='*72}")
    print(f"  Cortex Benchmark  —  {N_RUNS} runs × {len(PROMPTS)} prompts × 3 models")
    print(f"{'='*72}\n")

    # results[model_name][prompt_name] = stats
    results = {name: {} for name in ENDPOINTS}

    for prompt in PROMPTS:
        print(f"── Prompt: {prompt['name']} {'─'*(52-len(prompt['name']))}")
        print(f"  {'Model':<22}  {'TTFT':>8}  {'Total':>8}  {'Tokens':>7}  {'Tok/s':>7}")
        print(f"  {'-'*22}  {'-'*8}  {'-'*8}  {'-'*7}  {'-'*7}")

        for name, cfg in ENDPOINTS.items():
            print(f"  {name:<22}  ", end="", flush=True)
            stats = run_benchmark(name, cfg, prompt)
            results[name][prompt["name"]] = stats
            print(
                f"{fmt(stats['ttft_ms'], 'ms'):>8}  "
                f"{fmt(stats['total_ms'], 'ms'):>8}  "
                f"{fmt(stats['tokens'], '', 0):>7}  "
                f"{fmt(stats['tps'], '', 1):>7}"
            )
        print()

    # ── Summary table ─────────────────────────────────────────────────────────
    print(f"{'='*72}")
    print("  Summary (averaged across all prompts)")
    print(f"{'='*72}")
    print(f"  {'Model':<22}  {'Avg TTFT':>9}  {'Avg Total':>9}  {'Avg Tok/s':>10}")
    print(f"  {'-'*22}  {'-'*9}  {'-'*9}  {'-'*10}")

    for name in ENDPOINTS:
        rows = [v for v in results[name].values() if v["ttft_ms"] is not None]
        if not rows:
            print(f"  {name:<22}  {'ERROR':>9}  {'ERROR':>9}  {'ERROR':>10}")
            continue
        avg_ttft  = statistics.mean(r["ttft_ms"]  for r in rows)
        avg_total = statistics.mean(r["total_ms"] for r in rows)
        avg_tps   = statistics.mean(r["tps"]      for r in rows)
        print(
            f"  {name:<22}  {fmt(avg_ttft, 'ms'):>9}  "
            f"{fmt(avg_total, 'ms'):>9}  {fmt(avg_tps, ' tok/s'):>10}"
        )

    print(f"{'='*72}\n")

if __name__ == "__main__":
    main()
