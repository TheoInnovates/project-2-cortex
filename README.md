# Cortex

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white)
![NVIDIA](https://img.shields.io/badge/NVIDIA-76B900?logo=nvidia&logoColor=white)
![vLLM](https://img.shields.io/badge/vLLM-000000?logo=v&logoColor=white)
![Ray](https://img.shields.io/badge/Ray-028CF0?logo=ray&logoColor=white)
![Keycloak](https://img.shields.io/badge/Keycloak-4D4D4D?logo=keycloak&logoColor=white)
![Caddy](https://img.shields.io/badge/Caddy-1F88C0?logo=caddy&logoColor=white)
![OpenWebUI](https://img.shields.io/badge/Open_WebUI-000000?logo=openai&logoColor=white)
![Portainer](https://img.shields.io/badge/Portainer-13BEF9?logo=portainer&logoColor=white)

[![Secret Scan](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/secret-scan.yml/badge.svg)](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/secret-scan.yml)
[![Lint](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/lint.yml/badge.svg)](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/lint.yml)
[![Docker Compose Validate](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/docker-validate.yml/badge.svg)](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/docker-validate.yml)
[![Trivy Security Scan](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/trivy.yml/badge.svg)](https://github.com/TheoInnovates/project-2-cortex/actions/workflows/trivy.yml)

A self-hosted AI coding platform running on two NVIDIA DGX Spark GB10 nodes. Cortex extends [Synapse (project-1)](../project-1-synapse/README.md) with dedicated model roles served by vLLM, a browser-based chat interface via OpenWebUI, and a fully configured [opencode](https://opencode.ai) environment for AI-assisted software development — all on-premises with no cloud dependency.

---

## What you can do with Cortex

- **Vibe-code** in opencode with a 74B coding model running locally across two GPUs
- **Chat** with models in the browser via OpenWebUI (authenticated via Keycloak SSO)
- **Automate tasks** using the automator agent (planning, repo analysis, shell automation)
- **Review code** using dedicated review and IaC agents
- **Benchmark** model throughput with the included `benchmark.py`

---

## Architecture

```
Internet
    │ HTTPS (443)
    ▼
┌─────────────────────────────────────────────┐
│  spark-d5dd  —  192.168.100.10  (HEAD)      │
│                                             │
│  Caddy            :80/:443  reverse proxy   │
│  Keycloak         :8080     SSO / OIDC      │
│  PostgreSQL       :5432     Keycloak DB     │
│  OpenWebUI        :3000     browser chat    │
│  Portainer        :9000     container mgmt  │
│                                             │
│  ray-head         :6379     Ray cluster     │
│  vllm-coder-main  :8001  ┐  Qwen3-Coder-   │
│                          │  Next-FP8 TP=2   │
└──────────────────────────┼──────────────────┘
    Ray cluster (NCCL)     │
┌──────────────────────────┼──────────────────┐
│  spark-06ad  —  192.168.100.11  (WORKER)    │
│                          │                  │
│  node-worker          ◄──┘  Ray worker      │
│  vllm-automator  :8002      Qwen3-32B-AWQ   │
└─────────────────────────────────────────────┘

vllm-coder-small  :8002  on spark-d5dd  (Qwen3-4B-AWQ)
```

---

## Models

| Role | Model | Context | Node | Port |
|------|-------|---------|------|------|
| coder-main | Qwen3-Coder-Next-FP8 | 131k tokens | spark-d5dd | 8001 |
| coder-small | Qwen3-4B-AWQ | 16k tokens | spark-d5dd | 8002 |
| automator | Qwen3-32B-AWQ | 40k tokens | spark-06ad | 8002 |

`coder-main` runs with tensor parallelism (TP=2) — the model is split across both GPUs via a Ray cluster, giving each node ~37 GB of the 74 GB model weight.

### GPU memory allocation

**spark-d5dd (128 GB unified)**
| Service | `gpu_memory_utilization` | Reserved |
|---------|--------------------------|---------|
| vllm-coder-main (TP shard) | 0.60 | ~77 GB |
| vllm-coder-small | 0.06 | ~8 GB |
| OS + Ray headroom | — | ~43 GB |

**spark-06ad (128 GB unified)**
| Service | `gpu_memory_utilization` | Reserved |
|---------|--------------------------|---------|
| node-worker (TP shard) | — (managed by Ray) | ~37 GB |
| vllm-automator | 0.25 | ~32 GB |

---

## Prerequisites

### Hardware
- 2× NVIDIA DGX Spark GB10 (or equivalent) nodes with shared L2 network
- NVIDIA driver ≥ 580 with CUDA Forward Compatibility enabled

### Software (both nodes)
- Docker Engine with the NVIDIA Container Toolkit
- Docker Compose v2

### Models
Download the following on the respective node before first boot:

**spark-d5dd**
```bash
huggingface-cli download Qwen/Qwen3-Coder-Next-FP8
huggingface-cli download Qwen/Qwen3-4B-AWQ
```

**spark-06ad**
```bash
huggingface-cli download Qwen/Qwen3-Coder-Next-FP8   # TP shard loaded by Ray
huggingface-cli download Qwen/Qwen3-32B-AWQ
```

---

## Setup

### 1. Clone and configure spark-d5dd

```bash
git clone <repo-url> project-2-cortex
cd project-2-cortex

cp .env.example .env
```

Edit `.env`:

```env
HEAD_IP=192.168.100.10
WORKER_IP=192.168.100.11

DOMAIN=your.domain.com
ACME_EMAIL=your@email.com

POSTGRES_DB=keycloak
POSTGRES_USER=keycloak
POSTGRES_PASSWORD=<strong-password>

VLLM_API_KEY=<your-api-key>

CODER_MAIN_MODEL=Qwen/Qwen3-Coder-Next-FP8
CODER_SMALL_MODEL=Qwen/Qwen3-4B-AWQ
AUTOMATOR_MODEL=Qwen/Qwen3-32B-AWQ
```

Configure Keycloak secrets:
```bash
cp keycloak/.env.example keycloak/.env
# edit keycloak/.env with your Keycloak admin credentials
```

Configure OpenWebUI:
```bash
# edit openwebui/.env — set WEBUI_SECRET_KEY and Keycloak OIDC credentials
```

### 2. Configure spark-06ad

Copy the worker files:
```bash
scp compose.worker.yml spark-06ad:~/cortex-worker.yml
scp vllm/start-automator.sh spark-06ad:~/start-automator.sh
scp .env spark-06ad:~/.env
```

### 3. Deploy spark-06ad first

```bash
ssh spark-06ad "docker compose -f ~/cortex-worker.yml up -d node-worker"
```

Wait for node-worker to be healthy before continuing.

### 4. Deploy spark-d5dd

```bash
# Start Ray head and infrastructure services
docker compose up -d ray-head caddy db keycloak portainer openwebui

# Once keycloak is healthy, start vLLM
docker compose up -d vllm-coder-main vllm-coder-small

# Once vllm-coder-main is healthy (~20 min), start automator on worker
ssh spark-06ad "docker compose -f ~/cortex-worker.yml up -d vllm-automator"
```

> **Note:** `vllm-coder-main` takes 15–25 minutes on first boot to load 74 GB of model weights and compile CUDA graphs. `vllm-coder-small` starts automatically once `vllm-coder-main` passes its health check.

### 5. Verify endpoints

```bash
# coder-main (TP=2)
curl -s -H "Authorization: Bearer $VLLM_API_KEY" http://192.168.100.10:8001/v1/models

# coder-small
curl -s -H "Authorization: Bearer $VLLM_API_KEY" http://192.168.100.10:8002/v1/models

# automator
curl -s -H "Authorization: Bearer $VLLM_API_KEY" http://192.168.100.11:8002/v1/models
```

---

## Restarting vllm-coder-main

Because `vllm-coder-main` uses a Ray cluster spanning both nodes, a clean restart requires recreating the full Ray session:

```bash
# 1. Stop vllm containers
docker compose stop vllm-coder-small vllm-coder-main

# 2. Restart ray-head (new session)
docker compose up -d --force-recreate ray-head

# 3. Reconnect worker to new session
ssh spark-06ad "docker compose -f ~/cortex-worker.yml up -d --force-recreate node-worker"

# 4. Start vllm
docker compose up -d --force-recreate vllm-coder-main vllm-coder-small
```

> **Never use `docker restart` on `vllm-coder-main`** — it kills the container but leaves stale Ray actors in the cluster, causing the next startup to deadlock.

---

## opencode

[opencode](https://opencode.ai) is an AI coding assistant that runs in your terminal. Cortex ships a ready-made config with role-specific agents.

### Install

```bash
# macOS / Linux
curl -fsSL https://opencode.ai/install | bash

# or via npm
npm install -g opencode-ai
```

### Configure

Copy the project config to your global opencode directory:

```bash
mkdir -p ~/.config/opencode
cp opencode/opencode.json ~/.config/opencode/opencode.json
```

Edit the file and set `apiKey` to your `VLLM_API_KEY` in each provider block, and confirm the `baseURL` IPs match your network.

### Agents

| Agent | Model | Purpose |
|-------|-------|---------|
| `plan` (default) | coder-main | Analyse codebase, produce implementation plan. No edits. |
| `build` | coder-main | Implement changes with full edit and safe bash access. |
| `automator` | automator | Multi-step automation, repo analysis, shell tasks. |
| `review` | coder-main | Code review — bugs, security, maintainability. No edits. |
| `iac` | coder-main | OpenTofu / Terraform / Kubernetes infrastructure code. |
| `diagram` | coder-main | Architecture diagrams (Mermaid, D2, Draw.io). |
| `commit` | coder-small | Generate Conventional Commit messages. No edits. |

Invoke an agent with `/agent-name` inside an opencode session, e.g. `/build`.

### Launch

```bash
cd your-project
opencode
```

---

## OpenWebUI

OpenWebUI is available at `https://<DOMAIN>` and connects to all three vLLM endpoints. Login is handled by Keycloak SSO. Use the model selector to choose between:

- `Qwen3-Coder-Next` — best for technical writing and code-heavy queries
- `Qwen3-32B` — best for general reasoning and documentation
- `Qwen3-4B` — fast responses for simple tasks

---

## Services

| Service | URL |
|---------|-----|
| OpenWebUI | `https://<DOMAIN>` |
| Keycloak admin | `https://keycloak.<DOMAIN>` |
| Portainer | `https://portainer.<DOMAIN>` |
| coder-main API | `http://192.168.100.10:8001/v1` |
| coder-small API | `http://192.168.100.10:8002/v1` |
| automator API | `http://192.168.100.11:8002/v1` |

---

## Benchmarking

```bash
python3 benchmark.py
```

Runs a throughput benchmark against the configured vLLM endpoints.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `vllm-coder-main` stuck loading at N% | Stale Ray actors from prior restart | Full Ray cluster restart (see above) |
| Tool calls land in `content` not `tool_calls` | Wrong `--tool-call-parser` | Qwen3-Coder-Next uses `qwen3_xml`; Qwen3-32B and Qwen3-4B use `hermes` |
| NCCL AllReduce errors on first inference | Expected on GB10 unified memory | Normal — vLLM retries automatically; succeeds on 2nd or 3rd attempt |
| Ray OOM kills EngineCore workers | Unified memory pool exhausted | Ensure `RAY_memory_usage_threshold=0.99` in ray-head and `--gpu-memory-utilization ≤ 0.60` |
| opencode responds but takes no action | `permission` not set for default session | Ensure top-level `"permission": "allow"` is in `opencode.json` |
