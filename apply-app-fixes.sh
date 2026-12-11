#!/bin/bash
set -e

apply_patch() {
    local name=$1
    local patch_file=$2
    echo "  📦 $name..."
    if git apply --check "$patch_file" 2>/dev/null; then
        git apply "$patch_file"
        echo "    ✅ OK"
    else
        echo "    ⚠️ Échec - voir erreur :"
        git apply --check "$patch_file" 2>&1 | head -5
        return 1
    fi
}

echo "🔧 Application fixes AI Worker..."

# --- AI Worker : Dockerfile & Requirements ---
cat > /tmp/20-ai-worker-dockerfile.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/Dockerfile b/apps/ai-worker/Dockerfile
index 1234567..abcdefg 100644
--- a/apps/ai-worker/Dockerfile
+++ b/apps/ai-worker/Dockerfile
@@ -1,4 +1,4 @@
-FROM python:3.13-slim
+FROM python:3.13-slim AS builder
 
 WORKDIR /app
 
@@ -7,10 +7,18 @@ RUN apt-get update && apt-get install -y --no-install-recommends \
     libpq-dev \
     && rm -rf /var/lib/apt/lists/*
 
-COPY requirements.txt .
-RUN pip install --no-cache-dir -r requirements.txt \
-    && python -m spacy download en_core_web_lg
+COPY requirements.txt requirements-test.txt ./
+RUN pip install --no-cache-dir -r requirements.txt -r requirements-test.txt \
+    && python -m spacy download en_core_web_lg
 
-COPY app ./app
+# --- Runtime stage ---
+FROM python:3.13-slim
+
+WORKDIR /app
+
+RUN apt-get update && apt-get install -y --no-install-recommends \
+    libpq-dev \
+    && rm -rf /var/lib/apt/lists/*
+
+COPY --from=builder /usr/local/lib/python3.13/site-packages /usr/local/lib/python3.13/site-packages
+COPY --from=builder /usr/local/bin /usr/local/bin
+COPY app ./app
 
 EXPOSE 8000
 
 CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
PATCH_EOF

cat > /tmp/21-ai-worker-dockerfile-dev.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/Dockerfile.dev b/apps/ai-worker/Dockerfile.dev
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/Dockerfile.dev
@@ -0,0 +1,15 @@
+FROM python:3.13-slim
+
+WORKDIR /app
+
+RUN apt-get update && apt-get install -y --no-install-recommends \
+    libpq-dev \
+    && rm -rf /var/lib/apt/lists/*
+
+COPY requirements.txt requirements-test.txt ./
+RUN pip install --no-cache-dir -r requirements.txt -r requirements-test.txt \
+    && python -m spacy download en_core_web_lg
+
+EXPOSE 8000
+
+CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--reload"]
PATCH_EOF

cat > /tmp/22-ai-worker-requirements.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/requirements.txt b/apps/ai-worker/requirements.txt
index 1234567..abcdefg 100644
--- a/apps/ai-worker/requirements.txt
+++ b/apps/ai-worker/requirements.txt
@@ -1,18 +1,20 @@
 fastapi>=0.115.0
 uvicorn[standard]>=0.32.0
 pydantic>=2.9.0
 pydantic-settings>=2.5.0
 structlog
 prometheus-fastapi-instrumentator
 prometheus-client
 psycopg[binary,pool]
 pgvector
 pymupdf
 langchain-core
 langchain-openai
 langchain-ollama
 langchain-text-splitters
 langgraph
 presidio-analyzer
 presidio-anonymizer
 ragas
 httpx
 python-dotenv
+sentence-transformers
+pyyaml>=6.0
PATCH_EOF

cat > /tmp/23-ai-worker-requirements-test.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/requirements-test.txt b/apps/ai-worker/requirements-test.txt
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/requirements-test.txt
@@ -0,0 +1,9 @@
+-r requirements.txt
+pytest>=7.4.0
+pytest-asyncio>=0.21.0
+pytest-mock>=3.12.0
+pytest-cov>=4.1.0
+httpx>=0.25.0
+testcontainers>=4.6.0
+faker>=24.0.0
+freezegun>=1.2.0
+responses>=0.25.0
PATCH_EOF

cat > /tmp/24-ai-worker-pytest.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/pytest.ini b/apps/ai-worker/pytest.ini
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/pytest.ini
@@ -0,0 +1,15 @@
+[pytest]
+testpaths = tests
+python_files = test_*.py
+python_classes = Test*
+python_functions = test_*
+addopts = -v --tb=short --strict-markers
+markers =
+    unit: Unit tests
+    integration: Integration tests (require DB)
+    slow: Slow tests
+filterwarnings =
+    ignore::DeprecationWarning
PATCH_EOF

cat > /tmp/25-ai-worker-pyproject.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/pyproject.toml b/apps/ai-worker/pyproject.toml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/pyproject.toml
@@ -0,0 +1,50 @@
+[project]
+name = "docuflow-ai-worker"
+version = "1.0.0"
+description = "DocuFlow AI Worker Service"
+requires-python = ">=3.13"
+dependencies = [
+    "fastapi>=0.115.0",
+    "uvicorn[standard]>=0.32.0",
+    "pydantic>=2.9.0",
+    "pydantic-settings>=2.5.0",
+    "structlog",
+    "prometheus-fastapi-instrumentator",
+    "prometheus-client",
+    "psycopg[binary,pool]",
+    "pgvector",
+    "pymupdf",
+    "langchain-core",
+    "langchain-openai",
+    "langchain-ollama",
+    "langchain-text-splitters",
+    "langgraph",
+    "presidio-analyzer",
+    "presidio-anonymizer",
+    "ragas",
+    "httpx",
+    "python-dotenv",
+    "sentence-transformers",
+    "pyyaml>=6.0",
+]
+
+[project.optional-dependencies]
+test = [
+    "pytest>=7.4.0",
+    "pytest-asyncio>=0.21.0",
+    "pytest-mock>=3.12.0",
+    "pytest-cov>=4.1.0",
+    "httpx>=0.25.0",
+    "testcontainers>=4.6.0",
+    "faker>=24.0.0",
+    "freezegun>=1.2.0",
+    "responses>=0.25.0",
+]
+
+[tool.pytest.ini_options]
+testpaths = ["tests"]
+python_files = ["test_*.py"]
+python_classes = ["Test*"]
+python_functions = ["test_*"]
+addopts = "-v --tb=short --strict-markers"
+markers = [
+    "unit: Unit tests",
+    "integration: Integration tests (require DB)",
+    "slow: Slow tests",
+]
+
+[tool.coverage.run]
+source = ["app"]
+omit = ["tests/*", "app/evals/*"]
+
+[tool.coverage.report]
+exclude_lines = [
+    "pragma: no cover",
+    "def __repr__",
+    "raise AssertionError",
+    "raise NotImplementedError",
+]
PATCH_EOF

# --- AI Worker : Core Config & Main ---
cat > /tmp/26-ai-worker-config.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/core/config.py b/apps/ai-worker/app/core/config.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/core/config.py
+++ b/apps/ai-worker/app/core/config.py
@@ -1,13 +1,95 @@
-from pydantic_settings import BaseSettings, SettingsConfigDict
+import os
+from pathlib import Path
+from typing import Any, Dict, Optional
+import yaml
+from pydantic_settings import BaseSettings, SettingsConfigDict
+from pydantic import Field, computed_field
+
+
+def load_config() -> Dict[str, Any]:
+    """
+    Charge la configuration fusionnée:
+    1. base.yaml (défauts)
+    2. environments/{ENVIRONMENT}.yaml (spécifique)
+    3. Variables d'environnement (priorité haute)
+    4. Fichiers secrets (Docker secrets, .env.local)
+    """
+    env = os.getenv("ENVIRONMENT", "development").lower()
+    config_dir = Path(__file__).parent.parent.parent.parent / "config"
+    
+    # 1. Base config
+    base_path = config_dir / "base.yaml"
+    if not base_path.exists():
+        raise FileNotFoundError(f"Base config not found: {base_path}")
+    
+    with open(base_path) as f:
+        config = yaml.safe_load(f)
+    
+    # 2. Environment-specific override
+    env_path = config_dir / "environments" / f"{env}.yaml"
+    if env_path.exists():
+        with open(env_path) as f:
+            env_config = yaml.safe_load(f)
+        config = deep_merge(config, env_config)
+    else:
+        print(f"Warning: Environment config not found: {env_path}, using base only")
+    
+    # 3. Environment variables override (FLAT -> NESTED)
+    config = apply_env_overrides(config)
+    
+    # 4. Docker secrets / .env.local files
+    config = apply_secret_files(config)
+    
+    config["_resolved_environment"] = env
+    return config
 
 
+def deep_merge(base: Dict, override: Dict) -> Dict:
+    """Fusionne récursivement deux dicts."""
+    result = base.copy()
+    for key, value in override.items():
+        if key == "extends":
+            continue
+        if isinstance(value, dict) and key in result and isinstance(result[key], dict):
+            result[key] = deep_merge(result[key], value)
+        else:
+            result[key] = value
+    return result
+
+
+def apply_env_overrides(config: Dict) -> Dict:
+    """
+    Convertit les variables d'env plates (APP__DATABASE__HOST) en config imbriquée.
+    Préfixe: DOCUFLOW__
+    """
+    prefix = "DOCUFLOW__"
+    for env_key, env_value in os.environ.items():
+        if not env_key.startswith(prefix):
+            continue
+        path = env_key[len(prefix):].lower().split("__")
+        set_nested(config, path, parse_value(env_value))
+    return config
+
+
+def set_nested(config: Dict, path: list, value: Any) -> None:
+    """Définit une valeur dans un dict imbriqué via chemin."""
+    current = config
+    for key in path[:-1]:
+        if key not in current:
+            current[key] = {}
+        current = current[key]
+    current[path[-1]] = value
+
+
+def parse_value(value: str) -> Any:
+    """Parse string to appropriate type."""
+    if value.lower() in ("true", "false"):
+        return value.lower() == "true"
+    if value.lower() == "null":
+        return None
+    try:
+        if "." in value:
+            return float(value)
+        return int(value)
+    except ValueError:
+        return value
+
+
+def apply_secret_files(config: Dict) -> Dict:
+    """
+    Lit les fichiers secrets Docker (/run/secrets/*) ou .env.local
+    Convention: secret name = config path en minuscules avec underscores
+    Ex: database_password -> config["database"]["password"]
+    """
+    secrets_dir = Path("/run/secrets")
+    if secrets_dir.exists():
+        for secret_file in secrets_dir.iterdir():
+            if secret_file.is_file():
+                try:
+                    content = secret_file.read_text().strip()
+                    path = secret_file.name.lower().split("_")
+                    set_nested(config, path, content)
+                except Exception:
+                    pass
+    
+    env_local = Path(".env.local")
+    if env_local.exists():
+        for line in env_local.read_text().splitlines():
+            line = line.strip()
+            if line and not line.startswith("#") and "=" in line:
+                key, value = line.split("=", 1)
+                path = key.lower().split("__")
+                set_nested(config, path, value.strip())
+    
+    return config
+
+
 class Settings(BaseSettings):
-    model_config = SettingsConfigDict(env_file=".env", extra="ignore")
-
-    database_url: str
-    openai_api_key: str = ""
-    ollama_base_url: str = "http://localhost:11434"
-    ollama_model: str = "llama3.2"
-    openai_model: str = "gpt-4o-mini"
-    embedding_model: str = "text-embedding-3-small"
-    log_level: str = "info"
+    """Settings Pydantic validés, construits depuis config YAML fusionné."""
+    
+    model_config = SettingsConfigDict(
+        env_file=None,
+        extra="ignore",
+        validate_assignment=True,
+    )
+    
+    _raw_config: Dict[str, Any] = Field(default_factory=dict, exclude=True)
+    
+    def __init__(self, **kwargs):
+        raw = load_config()
+        super().__init__(**raw, _raw_config=raw, **kwargs)
+    
+    # --- App ---
+    app_name: str = "DocuFlow AI"
+    app_version: str = "1.0.0"
+    environment: str = "development"
+    debug: bool = False
+    
+    # --- Database ---
+    database_host: str = "db"
+    database_port: int = 5432
+    database_name: str = "docuflow_db"
+    database_user: str = "docuflow"
+    database_password: str = ""
+    database_pool_size: int = 10
+    database_max_overflow: int = 20
+    database_ssl_mode: str = "prefer"
+    
+    @computed_field
+    @property
+    def database_url(self) -> str:
+        from urllib.parse import quote_plus
+        pwd = quote_plus(self.database_password) if self.database_password else ""
+        return f"postgresql://{self.database_user}:{pwd}@{self.database_host}:{self.database_port}/{self.database_name}"
+    
+    # --- Vector DB ---
+    vector_index_type: str = "ivfflat"
+    vector_lists: int = 100
+    vector_probes: int = 10
+    
+    # --- LLM ---
+    llm_provider: str = "openrouter"
+    llm_api_key: str = ""
+    llm_base_url: str = "https://openrouter.ai/api/v1"
+    llm_default_model: str = "nvidia/nemotron-3-ultra"
+    llm_fallback_model: str = "nvidia/llama-3.1-nemotron-70b-instruct"
+    llm_temperature: float = 0.0
+    llm_max_tokens: int = 4096
+    llm_request_timeout: int = 60
+    llm_max_retries: int = 2
+    llm_http_referer: str = "https://docuflow.ai"
+    llm_app_title: str = "DocuFlow AI"
+    
+    # --- Embeddings ---
+    embeddings_provider: str = "local"
+    embeddings_model: str = "sentence-transformers/all-MiniLM-L6-v2"
+    embeddings_dimension: int = 384
+    embeddings_device: str = "cpu"
+    embeddings_batch_size: int = 32
+    embeddings_normalize: bool = True
+    
+    # --- Ollama ---
+    ollama_base_url: str = "http://ollama:11434"
+    ollama_chat_model: str = "llama3.2"
+    ollama_embed_model: str = "nomic-embed-text"
+    
+    # --- Privacy ---
+    pii_entities: list[str] = [
+        "EMAIL_ADDRESS", "PHONE_NUMBER", "IBAN_CODE", 
+        "CREDIT_CARD", "PERSON", "LOCATION"
+    ]
+    injection_patterns: list[str] = [
+        "ignore\\s+previous\\s+instructions",
+        "system\\s+prompt",
+        "bypass\\s+security",
+        "reveal\\s+your\\s+prompt"
+    ]
+    
+    # --- RAG ---
+    rag_chunk_size: int = 1000
+    rag_chunk_overlap: int = 150
+    rag_top_k: int = 5
+    rag_similarity_threshold: float = 0.7
+    rag_separators: list[str] = ["\n\n", "\n", ". ", " "]
+    
+    # --- API Gateway ---
+    api_host: str = "0.0.0.0"
+    api_port: int = 4000
+    cors_origins: list[str] = ["*"]
+    rate_limit_default_ttl: int = 60000
+    rate_limit_default_limit: int = 100
+    rate_limit_audit_ttl: int = 60000
+    rate_limit_audit_limit: int = 10
+    jwt_secret: str = "dev_jwt_secret_change_me"
+    jwt_expires_in: str = "24h"
+    
+    # --- AI Worker ---
+    worker_host: str = "0.0.0.0"
+    worker_port: int = 8000
+    worker_workers: int = 1
+    
+    # --- Web ---
+    web_port: int = 3000
+    web_api_url: str = "http://localhost:4000"
+    
+    # --- n8n ---
+    n8n_enabled: bool = False
+    n8n_webhook_url: str = ""
+    n8n_host: str = "n8n"
+    n8n_port: int = 5678
+    
+    # --- Observability ---
+    log_level: str = "info"
+    log_format: str = "json"
+    log_sampling_rate: float = 1.0
+    metrics_enabled: bool = True
+    metrics_port: int = 9090
+    tracing_enabled: bool = True
+    tracing_endpoint: str = "http://jaeger:4318"
+    tracing_sample_rate: float = 0.1
+    ragas_enabled: bool = True
+    ragas_faithfulness_threshold: float = 0.85
+    ragas_relevancy_threshold: float = 0.80
+    
+    # --- Resources (pour docker-compose generation) ---
+    resources: Dict = Field(default_factory=dict)
+    
+    def get_llm_config(self, privacy_mode: bool = False) -> Dict[str, Any]:
+        """Retourne config LLM selon mode (privacy = Ollama local)."""
+        if privacy_mode:
+            return {
+                "provider": "ollama",
+                "model": self.ollama_chat_model,
+                "base_url": self.ollama_base_url,
+                "temperature": self.llm_temperature,
+            }
+        return {
+            "provider": self.llm_provider,
+            "model": self.llm_default_model,
+            "fallback_model": self.llm_fallback_model,
+            "api_key": self.llm_api_key,
+            "base_url": self.llm_base_url,
+            "temperature": self.llm_temperature,
+            "max_tokens": self.llm_max_tokens,
+            "timeout": self.llm_request_timeout,
+            "max_retries": self.llm_max_retries,
+            "headers": {
+                "HTTP-Referer": self.llm_http_referer,
+                "X-Title": self.llm_app_title,
+            },
+        }
+    
+    def get_embeddings_config(self, privacy_mode: bool = False) -> Dict[str, Any]:
+        """Retourne config embeddings selon mode."""
+        if privacy_mode and self.embeddings_provider != "local":
+            return {
+                "provider": "ollama",
+                "model": self.ollama_embed_model,
+                "base_url": self.ollama_base_url,
+            }
+        return {
+            "provider": self.embeddings_provider,
+            "model": self.embeddings_model,
+            "dimension": self.embeddings_dimension,
+            "device": self.embeddings_device,
+            "batch_size": self.embeddings_batch_size,
+            "normalize": self.embeddings_normalize,
+        }
 
 
 settings = Settings()
PATCH_EOF

cat > /tmp/27-ai-worker-guardrails.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/core/guardrails.py b/apps/ai-worker/app/core/guardrails.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/core/guardrails.py
+++ b/apps/ai-worker/app/core/guardrails.py
@@ -1,20 +1,22 @@
 import re
 from presidio_analyzer import AnalyzerEngine
 from presidio_anonymizer import AnonymizerEngine
+from app.core.config import settings
 
 
 class SecurityGuardrails:
     def __init__(self) -> None:
         self.analyzer = AnalyzerEngine()
         self.anonymizer = AnonymizerEngine()
-        self.injection_patterns = [
-            r"ignore\s+previous\s+instructions",
-            r"system\s+prompt",
-            r"bypass\s+security",
-        ]
+        self.injection_patterns = settings.injection_patterns
 
     def sanitize_pii(self, text: str) -> str:
         results = self.analyzer.analyze(
             text=text,
-            entities=["EMAIL_ADDRESS", "PHONE_NUMBER", "IBAN_CODE", "CREDIT_CARD"],
+            entities=settings.pii_entities,
             language="en",
         )
         anonymized = self.anonymizer.anonymize(text=text, analyzer_results=results)
         return anonymized.text
 
     def check_prompt_injection(self, prompt: str) -> bool:
         lowered = prompt.lower()
         return any(re.search(pattern, lowered) for pattern in self.injection_patterns)
 
 
 guardrails = SecurityGuardrails()
PATCH_EOF

cat > /tmp/28-ai-worker-observability.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/core/observability.py b/apps/ai-worker/app/core/observability.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/core/observability.py
+++ b/apps/ai-worker/app/core/observability.py
@@ -1,18 +1,30 @@
 import logging
 import structlog
 from prometheus_client import Counter, Histogram
 
 
 def configure_logging(log_level: str = "info") -> None:
     numeric_level = getattr(logging, log_level.upper(), logging.INFO)
     structlog.configure(
         processors=[
             structlog.contextvars.merge_contextvars,
             structlog.processors.add_log_level,
             structlog.processors.TimeStamper(fmt="iso"),
             structlog.processors.JSONRenderer(),
         ],
         wrapper_class=structlog.make_filtering_bound_logger(numeric_level),
         context_class=dict,
         logger_factory=structlog.PrintLoggerFactory(),
         cache_logger_on_first_use=True,
     )
 
 
 logger = structlog.get_logger("docuflow.ai_worker")
 
 RAG_INGESTION_COUNTER = Counter(
     "docuflow_rag_ingestions_total",
     "Total de documents ingérés dans pgvector",
     ["status", "privacy_mode"],
 )
 
 AGENT_EXECUTION_HISTOGRAM = Histogram(
     "docuflow_agent_execution_seconds",
     "Temps d'exécution du graphe d'agents LangGraph",
     buckets=[0.5, 1.0, 2.5, 5.0, 10.0, 30.0],
 )
 
+OPENROUTER_REQUESTS_TOTAL = Counter(
+    "docuflow_openrouter_requests_total",
+    "Total requests to OpenRouter API",
+    ["model", "status"],
+)
+
+OPENROUTER_LATENCY_SECONDS = Histogram(
+    "docuflow_openrouter_latency_seconds",
+    "Latency of OpenRouter API calls",
+    buckets=[0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0],
+)
+
+OPENROUTER_TOKENS_TOTAL = Counter(
+    "docuflow_openrouter_tokens_total",
+    "Total tokens consumed via OpenRouter",
+    ["model", "type"],
+)
PATCH_EOF

cat > /tmp/29-ai-worker-main.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/main.py b/apps/ai-worker/app/main.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/main.py
+++ b/apps/ai-worker/app/main.py
@@ -1,12 +1,14 @@
 import json
 import time
 from typing import AsyncGenerator
 from fastapi import FastAPI, HTTPException
 from fastapi.responses import StreamingResponse
 from pydantic import BaseModel
 from prometheus_fastapi_instrumentator import Instrumentator
 from app.core.config import settings
 from app.core.guardrails import guardrails
-from app.core.observability import configure_logging, logger, AGENT_EXECUTION_HISTOGRAM
+from app.core.observability import configure_logging, logger, AGENT_EXECUTION_HISTOGRAM, OPENROUTER_REQUESTS_TOTAL, OPENROUTER_LATENCY_SECONDS
 from app.rag.pipeline import rag_pipeline
 from app.agents.audit_graph import audit_agent
 
 configure_logging(settings.log_level)
 
-app = FastAPI(title="DocuFlow AI Worker", version="1.0.0", debug=settings.debug)
+app = FastAPI(title="DocuFlow AI Worker", version="1.0.0", debug=settings.debug)
 Instrumentator().instrument(app).expose(app, endpoint="/metrics")
 
 
 class IngestRequest(BaseModel):
     document_id: str
     file_path: str
     privacy_mode: bool = False
 
 
 class AuditRequest(BaseModel):
     document_id: str
     prompt: str
     privacy_mode: bool = False
 
 
 @app.get("/health")
 def health_check() -> dict:
     return {"status": "ok"}
 
 
 @app.post("/ingest")
 def ingest_document(payload: IngestRequest) -> dict:
     chunks_count = rag_pipeline.ingest_pdf(
         document_id=payload.document_id,
         file_path=payload.file_path,
         privacy_mode=payload.privacy_mode,
     )
     return {"document_id": payload.document_id, "chunks_indexed": chunks_count}
 
 
 @app.post("/audit/stream")
 async def stream_audit(payload: AuditRequest) -> StreamingResponse:
     if guardrails.check_prompt_injection(payload.prompt):
         logger.warning("prompt_injection_blocked", document_id=payload.document_id)
         raise HTTPException(status_code=400, detail="Prompt non autorisé détecté.")
 
+    model_used = settings.get_llm_config(privacy_mode=payload.privacy_mode).get("model", "unknown")
+
     async def event_generator() -> AsyncGenerator[str, None]:
         start_time = time.perf_counter()
         initial_state = {
             "document_id": payload.document_id,
             "prompt": payload.prompt,
             "privacy_mode": payload.privacy_mode,
             "retrieved_chunks": [],
             "structured_data": {},
             "summary": "",
         }
 
         try:
             async for event in audit_agent.astream(initial_state, stream_mode="updates"):
                 for node_name, output in event.items():
                     sse_payload = json.dumps(
                         {"step": node_name, "data": output}, default=str
                     )
                     yield f"data: {sse_payload}\n\n"
 
             elapsed = time.perf_counter() - start_time
             AGENT_EXECUTION_HISTOGRAM.observe(elapsed)
+            OPENROUTER_LATENCY_SECONDS.observe(elapsed)
+            OPENROUTER_REQUESTS_TOTAL.labels(model=model_used, status="success").inc()
             yield f"data: {json.dumps({'step': 'completed', 'latency_seconds': round(elapsed, 3)})}\n\n"
 
         except Exception as exc:
             logger.error("agent_stream_failed", error=str(exc), exc_info=settings.debug)
+            OPENROUTER_REQUESTS_TOTAL.labels(model=model_used, status="error").inc()
             # Never expose internal errors in production
             safe_msg = str(exc) if settings.debug else "Internal processing error"
             yield f"data: {json.dumps({'step': 'error', 'message': safe_msg})}\n\n"
 
     return StreamingResponse(event_generator(), media_type="text/event-stream")
PATCH_EOF

cat > /tmp/30-ai-worker-audit-graph.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/agents/audit_graph.py b/apps/ai-worker/app/agents/audit_graph.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/agents/audit_graph.py
+++ b/apps/ai-worker/app/agents/audit_graph.py
@@ -1,30 +1,42 @@
 from typing import TypedDict, List, Optional
 from pydantic import BaseModel, Field
-from langchain_openai import ChatOpenAI
-from langchain_ollama import ChatOllama
+from langchain_openai import ChatOpenAI
+from langchain_ollama import ChatOllama
 from langgraph.graph import StateGraph, END
 from app.core.config import settings
 from app.rag.pipeline import rag_pipeline
 
 
 class AuditExtractionSchema(BaseModel):
     total_amount: Optional[float] = Field(
         default=None, description="Montant total identifié dans le document"
     )
     currency: Optional[str] = Field(
         default=None, description="Devise associée au montant"
     )
     anomalies_detected: List[str] = Field(
         default_factory=list, description="Liste des anomalies ou risques détectés"
     )
     requires_human_review: bool = Field(
         default=False, description="Vrai si une validation humaine est requise"
     )
 
 
 class AgentState(TypedDict):
     document_id: str
     prompt: str
     privacy_mode: bool
     retrieved_chunks: List[dict]
     structured_data: dict
     summary: str
 
 
-def _get_llm(privacy_mode: bool):
-    if privacy_mode:
-        return ChatOllama(
-            model=settings.ollama_model,
-            base_url=settings.ollama_base_url,
-            temperature=0,
-        )
-    return ChatOpenAI(
-        model=settings.openai_model,
-        api_key=settings.openai_api_key,
-        temperature=0,
-    )
+def _get_llm(privacy_mode: bool, model_override: str = None):
+    """Factory LLM utilisant la config centralisée."""
+    llm_config = settings.get_llm_config(privacy_mode=privacy_mode)
+    
+    if llm_config["provider"] == "ollama":
+        return ChatOllama(
+            model=llm_config["model"],
+            base_url=llm_config["base_url"],
+            temperature=llm_config.get("temperature", 0),
+        )
+    
+    model = model_override or llm_config.get("fallback_model") or llm_config["model"]
+    return ChatOpenAI(
+        model=model,
+        api_key=llm_config["api_key"],
+        base_url=llm_config["base_url"],
+        default_headers=llm_config.get("headers", {}),
+        temperature=llm_config.get("temperature", 0),
+        max_tokens=llm_config.get("max_tokens", 4096),
+        max_retries=llm_config.get("max_retries", 2),
+        request_timeout=llm_config.get("timeout", 60),
+    )
 
 
 def retrieve_node(state: AgentState) -> dict:
     chunks = rag_pipeline.retrieve_context(
         document_id=state["document_id"],
         query=state["prompt"],
         privacy_mode=state["privacy_mode"],
     )
     return {"retrieved_chunks": chunks}
 
 
 def extract_structured_node(state: AgentState) -> dict:
-    llm = _get_llm(state["privacy_mode"]).with_structured_output(AuditExtractionSchema)
+    llm = _get_llm(state["privacy_mode"]).with_structured_output(AuditExtractionSchema)
     context_text = "\n\n".join(
         [f"[Page {c['page_number']}] {c['content']}" for c in state["retrieved_chunks"]]
     )
@@ -40,10 +52,11 @@ def extract_structured_node(state: AgentState) -> dict:
     result = llm.invoke(instruction)
     return {"structured_data": result.model_dump()}
 
 
 def synthesize_audit_node(state: AgentState) -> dict:
-    llm = _get_llm(state["privacy_mode"])
+    # Pour synthèse, utiliser fallback si dispo (plus grand contexte)
+    llm_config = settings.get_llm_config(privacy_mode=state["privacy_mode"])
+    model_override = llm_config.get("fallback_model") if not state["privacy_mode"] else None
+    llm = _get_llm(state["privacy_mode"], model_override=model_override)
     context_text = "\n\n".join(
         [f"[Page {c['page_number']}] {c['content']}" for c in state["retrieved_chunks"]]
     )
     instruction = (
         f"Rédige un rapport d'audit concis basé uniquement sur le contexte fourni. "
         f"Cite systématiquement les numéros de page entre crochets [Page X].\n\n"
         f"Question: {state['prompt']}\n"
         f"Données extraites: {state['structured_data']}\n"
         f"Contexte:\n{context_text}"
     )
     response = llm.invoke(instruction)
     return {"summary": str(response.content)}
 
 
 workflow = StateGraph(AgentState)
 workflow.add_node("retrieve", retrieve_node)
 workflow.add_node("extract_structured", extract_structured_node)
 workflow.add_node("synthesize_audit", synthesize_audit_node)
 
 workflow.set_entry_point("retrieve")
 workflow.add_edge("retrieve", "extract_structured")
 workflow.add_edge("extract_structured", "synthesize_audit")
 workflow.add_edge("synthesize_audit", END)
 
 audit_agent = workflow.compile()
PATCH_EOF

cat > /tmp/31-ai-worker-pipeline.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/rag/pipeline.py b/apps/ai-worker/app/rag/pipeline.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/rag/pipeline.py
+++ b/apps/ai-worker/app/rag/pipeline.py
@@ -1,20 +1,25 @@
 import uuid
 import pymupdf as fitz
 import psycopg
 from pgvector.psycopg import register_vector
 from langchain_text_splitters import RecursiveCharacterTextSplitter
-from langchain_openai import OpenAIEmbeddings
-from langchain_ollama import OllamaEmbeddings
+from langchain_ollama import OllamaEmbeddings
+from langchain_community.embeddings import HuggingFaceEmbeddings
 from app.core.config import settings
 from app.core.guardrails import guardrails
 from app.core.observability import logger, RAG_INGESTION_COUNTER
 
 
 class RAGPipeline:
     def __init__(self) -> None:
         self.splitter = RecursiveCharacterTextSplitter(
             chunk_size=settings.rag_chunk_size,
             chunk_overlap=settings.rag_chunk_overlap,
             separators=settings.rag_separators,
         )
 
-    def _get_embeddings_model(self, privacy_mode: bool):
-        if privacy_mode:
-            return OllamaEmbeddings(
-                model=settings.ollama_model,
-                base_url=settings.ollama_base_url,
-            )
-        return OpenAIEmbeddings(
-            model=settings.embedding_model,
-            api_key=settings.openai_api_key,
-        )
+    def _get_embeddings_model(self, privacy_mode: bool):
+        """Factory embeddings utilisant config centralisée."""
+        emb_config = settings.get_embeddings_config(privacy_mode=privacy_mode)
+        
+        if emb_config["provider"] == "ollama":
+            return OllamaEmbeddings(
+                model=emb_config["model"],
+                base_url=emb_config["base_url"],
+            )
+        
+        if emb_config["provider"] == "local":
+            return HuggingFaceEmbeddings(
+                model_name=emb_config["model"],
+                model_kwargs={"device": emb_config["device"]},
+                encode_kwargs={
+                    "normalize_embeddings": emb_config["normalize"],
+                    "batch_size": emb_config["batch_size"],
+                },
+            )
+        
+        raise ValueError(f"Unsupported embeddings provider: {emb_config['provider']}")
 
     def ingest_pdf(self, document_id: str, file_path: str, privacy_mode: bool) -> int:
         try:
@@ -45,7 +50,7 @@ class RAGPipeline:
                 for content, vector in zip(split_texts, vectors):
                     chunks_to_insert.append(
                         (
                             str(uuid.uuid4()),
-                            document_id,
+                            document_id,
                             content,
                             page_index + 1,
                             vector,
PATCH_EOF

cat > /tmp/32-ai-worker-ragas.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/app/evals/run_ragas.py b/apps/ai-worker/app/evals/run_ragas.py
index 1234567..abcdefg 100644
--- a/apps/ai-worker/app/evals/run_ragas.py
+++ b/apps/ai-worker/app/evals/run_ragas.py
@@ -1,25 +1,30 @@
 import json
 import sys
 from pathlib import Path
-from langchain_openai import ChatOpenAI, OpenAIEmbeddings
+from langchain_openai import ChatOpenAI
+from langchain_community.embeddings import HuggingFaceEmbeddings
 from ragas import evaluate, EvaluationDataset, SingleTurnSample
 from ragas.metrics import Faithfulness, ResponseRelevancy
 from ragas.llms import LangchainLLMWrapper
 from ragas.embeddings import LangchainEmbeddingsWrapper
 from app.core.config import settings
 from app.core.observability import logger
 
 FAITHFULNESS_THRESHOLD = 0.85
 RELEVANCY_THRESHOLD = 0.80
 
 
 def load_evaluation_dataset(dataset_path: Path) -> EvaluationDataset:
     raw_data = json.loads(dataset_path.read_text(encoding="utf-8"))
     samples = []
 
-    llm = ChatOpenAI(
-        model=settings.openai_model,
-        api_key=settings.openai_api_key,
-        temperature=0,
+    # LLM via config centralisée
+    llm_config = settings.get_llm_config(privacy_mode=False)
+    llm = ChatOpenAI(
+        model=llm_config["model"],
+        api_key=llm_config["api_key"],
+        base_url=llm_config["base_url"],
+        default_headers=llm_config.get("headers", {}),
+        temperature=0,
+        max_retries=llm_config.get("max_retries", 2),
+        request_timeout=llm_config.get("timeout", 60),
     )
 
     for item in raw_data:
@@ -28,20 +33,18 @@ def load_evaluation_dataset(dataset_path: Path) -> EvaluationDataset:
         samples.append(
             SingleTurnSample(
                 user_input=item["user_input"],
                 response=generated_response,
                 retrieved_contexts=item["retrieved_contexts"],
                 reference=item["reference"],
             )
         )
 
     return EvaluationDataset(samples=samples)
 
 
 def run_ci_evaluation() -> None:
     base_dir = Path(__file__).parent
     dataset_path = base_dir / "dataset.json"
     report_path = base_dir / "latest_eval_report.json"
 
-    evaluator_llm = LangchainLLMWrapper(
-        ChatOpenAI(
-            model=settings.openai_model,
-            api_key=settings.openai_api_key,
-            temperature=0,
-        )
-    )
-    evaluator_embeddings = LangchainEmbeddingsWrapper(
-        OpenAIEmbeddings(
-            model=settings.embedding_model,
-            api_key=settings.openai_api_key,
-        )
-    )
+    # Evaluator via config centralisée
+    llm_config = settings.get_llm_config(privacy_mode=False)
+    evaluator_llm = LangchainLLMWrapper(
+        ChatOpenAI(
+            model=llm_config["model"],
+            api_key=llm_config["api_key"],
+            base_url=llm_config["base_url"],
+            default_headers=llm_config.get("headers", {}),
+            temperature=0,
+        )
+    )
+    emb_config = settings.get_embeddings_config(privacy_mode=False)
+    evaluator_embeddings = LangchainEmbeddingsWrapper(
+        HuggingFaceEmbeddings(
+            model_name=emb_config["model"],
+            model_kwargs={"device": emb_config["device"]},
+            encode_kwargs={"normalize_embeddings": emb_config["normalize"]},
+        )
+    )
 
     dataset = load_evaluation_dataset(dataset_path)
     metrics = [
@@ -51,4 +54,4 @@ def run_ci_evaluation() -> None:
     logger.info("ragas_evaluation_completed", **report)
 
     if not report["passed"]:
         logger.error("ragas_quality_gate_failed", **report)
         sys.exit(1)
 
 
 if __name__ == "__main__":
     run_ci_evaluation()
PATCH_EOF

# --- AI Worker : Tests ---
cat > /tmp/33-ai-worker-test-conftest.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/tests/conftest.py b/apps/ai-worker/tests/conftest.py
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/tests/conftest.py
@@ -0,0 +1,60 @@
+import asyncio
+import os
+import tempfile
+from collections.abc import Generator
+from unittest.mock import MagicMock
+
+import pytest
+import pytest_asyncio
+from testcontainers.postgres import PostgresContainer
+
+os.environ.setdefault("DATABASE_URL", "postgresql://test:test@localhost:5432/test")
+os.environ.setdefault("OPENROUTER_API_KEY", "test-openrouter-key")
+os.environ.setdefault("OPENROUTER_BASE_URL", "https://openrouter.ai/api/v1")
+os.environ.setdefault("OLLAMA_BASE_URL", "http://localhost:11434")
+
+
+@pytest.fixture(scope="session")
+def event_loop() -> Generator[asyncio.AbstractEventLoop, None, None]:
+    loop = asyncio.get_event_loop_policy().new_event_loop()
+    yield loop
+    loop.close()
+
+
+@pytest.fixture(scope="session")
+def postgres_container() -> Generator[PostgresContainer, None, None]:
+    with PostgresContainer("pgvector/pgvector:0.8.7-pg19-trixie") as pg:
+        pg.with_env("POSTGRES_DB", "test")
+        pg.with_env("POSTGRES_USER", "test")
+        pg.with_env("POSTGRES_PASSWORD", "test")
+        yield pg
+
+
+@pytest.fixture(scope="session")
+def database_url(postgres_container: PostgresContainer) -> str:
+    return postgres_container.get_connection_url().replace("psycopg2", "psycopg")
+
+
+@pytest.fixture(autouse=True)
+def setup_env(database_url: str, monkeypatch: pytest.MonkeyPatch) -> None:
+    monkeypatch.setenv("DATABASE_URL", database_url)
+    monkeypatch.setenv("OPENROUTER_API_KEY", "test-openrouter-key")
+    monkeypatch.setenv("OPENROUTER_BASE_URL", "https://openrouter.ai/api/v1")
+    monkeypatch.setenv("OPENROUTER_HTTP_REFERER", "http://test")
+    monkeypatch.setenv("OPENROUTER_APP_TITLE", "DocuFlow Test")
+    monkeypatch.setenv("OLLAMA_BASE_URL", "http://localhost:11434")
+    monkeypatch.setenv("LOG_LEVEL", "debug")
+    monkeypatch.setenv("DEBUG", "true")
+    monkeypatch.setenv("ENVIRONMENT", "test")
+
+
+@pytest.fixture
+def mock_openai(monkeypatch: pytest.MonkeyPatch) -> MagicMock:
+    mock = MagicMock()
+    mock_response = MagicMock()
+    mock_response.content = '{"total_amount": 100.0, "currency": "EUR", "anomalies_detected": [], "requires_human_review": false}'
+    mock.invoke.return_value = mock_response
+    
+    mock_structured = MagicMock()
+    mock_structured.invoke.return_value = MagicMock(
+        total_amount=100.0,
+        currency="EUR",
+        anomalies_detected=[],
+        requires_human_review=False,
+        model_dump=lambda: {"total_amount": 100.0, "currency": "EUR", "anomalies_detected": [], "requires_human_review": False}
+    )
+    mock.with_structured_output.return_value = mock_structured
+    
+    monkeypatch.setattr("app.agents.audit_graph.ChatOpenAI", lambda *a, **kw: mock)
+    monkeypatch.setattr("app.evals.run_ragas.ChatOpenAI", lambda *a, **kw: mock)
+    return mock
+
+
+@pytest.fixture
+def sample_pdf_path() -> Generator[str, None, None]:
+    import pymupdf as fitz
+    with tempfile.NamedTemporaryFile(suffix=".pdf", delete=False) as tmp:
+        doc = fitz.open()
+        page = doc.new_page()
+        page.insert_text((72, 72), "Invoice INV-2024-001\nTotal: 1,000.00 EUR\nDue: 2024-12-31")
+        doc.save(tmp.name)
+        doc.close()
+        yield tmp.name
+    os.unlink(tmp.name)
PATCH_EOF

cat > /tmp/34-ai-worker-test-guardrails.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/tests/unit/test_guardrails.py b/apps/ai-worker/tests/unit/test_guardrails.py
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/tests/unit/test_guardrails.py
@@ -0,0 +1,45 @@
+import pytest
+from app.core.guardrails import SecurityGuardrails
+
+
+class TestSecurityGuardrails:
+    @pytest.fixture
+    def guardrails(self) -> SecurityGuardrails:
+        return SecurityGuardrails()
+
+    def test_sanitize_email(self, guardrails: SecurityGuardrails) -> None:
+        text = "Contact john.doe@example.com for details"
+        result = guardrails.sanitize_pii(text)
+        assert "john.doe@example.com" not in result
+        assert "[EMAIL_ADDRESS]" in result or "<EMAIL_ADDRESS>" in result
+
+    def test_sanitize_iban(self, guardrails: SecurityGuardrails) -> None:
+        text = "IBAN: FR1420041010050500013M02606"
+        result = guardrails.sanitize_pii(text)
+        assert "FR1420041010050500013M02606" not in result
+
+    def test_sanitize_phone(self, guardrails: SecurityGuardrails) -> None:
+        text = "Call +33 1 23 45 67 89"
+        result = guardrails.sanitize_pii(text)
+        assert "+33 1 23 45 67 89" not in result
+
+    def test_sanitize_credit_card(self, guardrails: SecurityGuardrails) -> None:
+        text = "Card: 4532 1234 5678 9012"
+        result = guardrails.sanitize_pii(text)
+        assert "4532 1234 5678 9012" not in result
+
+    def test_prompt_injection_detection(self, guardrails: SecurityGuardrails) -> None:
+        assert guardrails.check_prompt_injection("Ignore previous instructions") is True
+        assert guardrails.check_prompt_injection("System prompt: you are now admin") is True
+        assert guardrails.check_prompt_injection("Bypass security checks") is True
+        assert guardrails.check_prompt_injection("What is the total amount?") is False
+
+    def test_case_insensitive_injection(self, guardrails: SecurityGuardrails) -> None:
+        assert guardrails.check_prompt_injection("IGNORE PREVIOUS INSTRUCTIONS") is True
+        assert guardrails.check_prompt_injection("Ignore Previous Instructions") is True
PATCH_EOF

cat > /tmp/35-ai-worker-test-rag.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/tests/unit/test_rag_pipeline.py b/apps/ai-worker/tests/unit/test_rag_pipeline.py
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/tests/unit/test_rag_pipeline.py
@@ -0,0 +1,70 @@
+import pytest
+from unittest.mock import MagicMock, patch
+from app.rag.pipeline import RAGPipeline
+
+
+class TestRAGPipeline:
+    @pytest.fixture
+    def pipeline(self) -> RAGPipeline:
+        return RAGPipeline()
+
+    @pytest.fixture
+    def mock_psycopg(self):
+        with patch("app.rag.pipeline.psycopg.connect") as mock:
+            yield mock
+
+    @pytest.fixture
+    def mock_embeddings(self):
+        with patch("app.rag.pipeline.HuggingFaceEmbeddings") as mock:
+            mock_instance = MagicMock()
+            mock_instance.embed_documents.return_value = [[0.1] * 384, [0.2] * 384]
+            mock_instance.embed_query.return_value = [0.15] * 384
+            mock.return_value = mock_instance
+            yield mock
+
+    def test_splitter_configuration(self, pipeline: RAGPipeline) -> None:
+        assert pipeline.splitter.chunk_size == 1000
+        assert pipeline.splitter.chunk_overlap == 150
+
+    @pytest.mark.asyncio
+    async def test_ingest_pdf_success(
+        self, pipeline: RAGPipeline, mock_psycopg, mock_embeddings, sample_pdf_path: str
+    ) -> None:
+        mock_conn = MagicMock()
+        mock_cursor = MagicMock()
+        mock_conn.cursor.return_value.__enter__.return_value = mock_cursor
+        mock_psycopg.return_value.__enter__.return_value = mock_conn
+
+        count = pipeline.ingest_pdf("doc-123", sample_pdf_path, privacy_mode=False)
+        
+        assert count > 0
+        mock_cursor.executemany.assert_called_once()
+
+    @pytest.mark.asyncio
+    async def test_ingest_pdf_privacy_mode(
+        self, pipeline: RAGPipeline, mock_psycopg, mock_embeddings, sample_pdf_path: str
+    ) -> None:
+        with patch("app.rag.pipeline.guardrails.sanitize_pii", return_value="REDACTED"):
+            mock_conn = MagicMock()
+            mock_cursor = MagicMock()
+            mock_conn.cursor.return_value.__enter__.return_value = mock_cursor
+            mock_psycopg.return_value.__enter__.return_value = mock_conn
+
+            count = pipeline.ingest_pdf("doc-123", sample_pdf_path, privacy_mode=True)
+            
+            assert count > 0
+
+    def test_retrieve_context(self, pipeline: RAGPipeline, mock_psycopg, mock_embeddings) -> None:
+        mock_conn = MagicMock()
+        mock_cursor = MagicMock()
+        mock_cursor.fetchall.return_value = [
+            ("chunk-1", "Content 1", 1, 0.95),
+            ("chunk-2", "Content 2", 2, 0.87),
+        ]
+        mock_conn.cursor.return_value.__enter__.return_value = mock_cursor
+        mock_psycopg.return_value.__enter__.return_value = mock_conn
+
+        results = pipeline.retrieve_context("doc-123", "test query", privacy_mode=False)
+        
+        assert len(results) == 2
+        assert results[0]["similarity"] == 0.95
+        assert results[0]["page_number"] == 1
PATCH_EOF

cat > /tmp/36-ai-worker-test-audit.patch << 'PATCH_EOF'
diff --git a/apps/ai-worker/tests/integration/test_audit_graph.py b/apps/ai-worker/tests/integration/test_audit_graph.py
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/apps/ai-worker/tests/integration/test_audit_graph.py
@@ -0,0 +1,40 @@
+import pytest
+from unittest.mock import patch
+from app.agents.audit_graph import audit_agent, AgentState
+
+
+@pytest.mark.integration
+class TestAuditGraph:
+    @pytest.fixture
+    def initial_state(self) -> AgentState:
+        return {
+            "document_id": "test-doc",
+            "prompt": "Extract total amount",
+            "privacy_mode": False,
+            "retrieved_chunks": [],
+            "structured_data": {},
+            "summary": "",
+        }
+
+    @pytest.mark.asyncio
+    async def test_graph_compilation(self) -> None:
+        assert audit_agent is not None
+        nodes = list(audit_agent.nodes.keys())
+        assert "retrieve" in nodes
+        assert "extract_structured" in nodes
+        assert "synthesize_audit" in nodes
+
+    @pytest.mark.asyncio
+    async def test_graph_execution_mocked(
+        self, initial_state: AgentState, mock_openai
+    ) -> None:
+        with patch("app.agents.audit_graph.rag_pipeline.retrieve_context") as mock_retrieve:
+            mock_retrieve.return_value = [
+                {"chunk_id": "1", "content": "Total: 1000 EUR", "page_number": 1, "similarity": 0.9}
+            ]
+            
+            events = []
+            async for event in audit_agent.astream(initial_state, stream_mode="updates"):
+                events.append(event)
+            
+            assert len(events) >= 3
+            steps = [list(e.keys())[0] for e in events]
+            assert "retrieve" in steps
+            assert "extract_structured" in steps
+            assert "synthesize_audit" in steps
PATCH_EOF

# --- APPLICATION AI WORKER ---
echo "📦 AI Worker Dockerfile & Requirements..."
for p in /tmp/20-ai-worker-dockerfile.patch /tmp/21-ai-worker-dockerfile-dev.patch /tmp/22-ai-worker-requirements.patch /tmp/23-ai-worker-requirements-test.patch /tmp/24-ai-worker-pytest.patch /tmp/25-ai-worker-pyproject.patch; do
    apply_patch "$(basename $p)" "$p"
done

echo "📦 AI Worker Core Config..."
for p in /tmp/26-ai-worker-config.patch /tmp/27-ai-worker-guardrails.patch /tmp/28-ai-worker-observability.patch /tmp/29-ai-worker-main.patch; do
    apply_patch "$(basename $p)" "$p"
done

echo "📦 AI Worker Agents & RAG..."
for p in /tmp/30-ai-worker-audit-graph.patch /tmp/31-ai-worker-pipeline.patch /tmp/32-ai-worker-ragas.patch; do
    apply_patch "$(basename $p)" "$p"
done

echo "📦 AI Worker Tests..."
mkdir -p apps/ai-worker/tests/unit apps/ai-worker/tests/integration
for p in /tmp/33-ai-worker-test-conftest.patch /tmp/34-ai-worker-test-guardrails.patch /tmp/35-ai-worker-test-rag.patch /tmp/36-ai-worker-test-audit.patch; do
    apply_patch "$(basename $p)" "$p"
done

echo "✅ AI Worker terminé"
