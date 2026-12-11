# DocuFlow AI — Autonomous Document Audit & RAG Platform

**DocuFlow AI** is a production-grade AI integration platform designed to ingest complex PDF documents, extract structured business data, detect anomalies via autonomous agents, and trigger real-time downstream workflows.

## Architecture Overview

```text
[Next.js 16 UI] <--- SSE Stream ---> [NestJS 12 API Gateway] ---> [n8n Webhook]

                                            |         |
                                     (Prisma 7)    (HTTP Stream)

                                            |         |
                                            v         v
                                    [PostgreSQL 19] <-- [FastAPI AI Worker]
                                      (pgvector)         (LangGraph + Ragas)
                                                               |
                                                               v
                                                      [OpenRouter (NVIDIA) / Ollama]
```

## Key AI Engineering & Production Capabilities

* **Hybrid RAG Pipeline (`pgvector` + `PyMuPDF`):** Semantic chunking with page-level metadata preservation for verifiable source citations.
* **Autonomous Agent Orchestration (`LangGraph`):** Multi-step reasoning workflow (*Retrieve -> Structured Extraction -> Audit Synthesis*) streamed in real time via Server-Sent Events (SSE).
* **Strict Structured Outputs:** Enforces deterministic JSON schemas for downstream ERP/CRM and **n8n** webhook automation.
* **Privacy & Security Guardrails:** Built-in PII redaction (Emails, IBAN, Phone, Credit Cards), prompt-injection detection, and seamless switching to local open-source LLMs via **Ollama**.
* **Free LLM via OpenRouter:** Uses **NVIDIA Nemotron-3-Ultra** (free tier) as default provider via OpenRouter, with OpenAI as fallback.
* **Automated LLMOps Quality Gate (`Ragas` + `GitHub Actions`):** CI/CD pipeline blocking deployments if *Faithfulness* (< 0.85) or *Answer Relevancy* (< 0.80) drops.
* **Full-Stack Observability:** Structured JSON logging (`Pino` & `Structlog`), metrics (`Prometheus`), dashboards (`Grafana`), and distributed tracing (`Jaeger`).

## Quick Start (Docker Compose)

```bash
cp .env.example .env
# Edit .env with your OPENROUTER_API_KEY (get free key at https://openrouter.ai)
docker compose -f docker-compose.dev.yml up --build -d
```

* **Web Dashboard:** `http://localhost:3000`
* **API Gateway:** `http://localhost:4000`
* **AI Worker Docs:** `http://localhost:8000/docs`
* **Grafana Monitoring:** `http://localhost:3001`
* **Jaeger Tracing:** `http://localhost:16686`

## LLM Provider Priority

1. **OpenRouter** (default) - Free NVIDIA Nemotron-3-Ultra via `OPENROUTER_API_KEY`
2. **OpenAI** (fallback) - Requires `OPENAI_API_KEY`
3. **Ollama** (privacy mode) - Local inference, no API key needed
