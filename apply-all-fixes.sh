#!/bin/bash
set -e

REPO_ROOT=$(pwd)
echo "🔧 Application des fixes sur $REPO_ROOT"

# --- Fonction helper ---
apply_patch() {
    local name=$1
    local patch_file=$2
    echo "  📦 $name..."
    if git apply --check "$patch_file" 2>/dev/null; then
        git apply "$patch_file"
        echo "    ✅ OK"
    else
        echo "    ⚠️ Échec - tentative manuelle..."
        return 1
    fi
}

# --- 1. Config Multi-Env (base) ---
cat > /tmp/01-config-base.patch << 'PATCH_EOF'
diff --git a/config/base.yaml b/config/base.yaml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/config/base.yaml
@@ -0,0 +1,85 @@
+# DocuFlow AI - Configuration de base (partagée par tous les environnements)
+
+app:
+  name: "DocuFlow AI"
+  version: "1.0.0"
+  api_prefix: "/api/v1"
+
+database:
+  host: "db"
+  port: 5432
+  name: "docuflow_db"
+  user: "docuflow"
+  pool_size: 10
+  max_overflow: 20
+  pool_timeout: 30
+  ssl_mode: "prefer"
+
+vector_db:
+  index_type: "ivfflat"
+  lists: 100
+  probes: 10
+
+llm:
+  provider: "openrouter"
+  default_model: "nvidia/nemotron-3-ultra"
+  fallback_model: "nvidia/llama-3.1-nemotron-70b-instruct"
+  temperature: 0
+  max_tokens: 4096
+  request_timeout: 60
+  max_retries: 2
+  http_referer: "https://docuflow.ai"
+  app_title: "DocuFlow AI"
+
+embeddings:
+  provider: "local"
+  model: "sentence-transformers/all-MiniLM-L6-v2"
+  dimension: 384
+  device: "cpu"
+  batch_size: 32
+  normalize: true
+
+ollama:
+  base_url: "http://ollama:11434"
+  chat_model: "llama3.2"
+  embed_model: "nomic-embed-text"
+
+privacy:
+  pii_entities:
+    - "EMAIL_ADDRESS"
+    - "PHONE_NUMBER"
+    - "IBAN_CODE"
+    - "CREDIT_CARD"
+    - "PERSON"
+    - "LOCATION"
+  injection_patterns:
+    - "ignore\\s+previous\\s+instructions"
+    - "system\\s+prompt"
+    - "bypass\\s+security"
+    - "reveal\\s+your\\s+prompt"
+
+rag:
+  chunk_size: 1000
+  chunk_overlap: 150
+  top_k: 5
+  similarity_threshold: 0.7
+  separators: ["\n\n", "\n", ". ", " "]
+
+api_gateway:
+  host: "0.0.0.0"
+  port: 4000
+  cors_origins: ["*"]
+  rate_limit:
+    default:
+      ttl: 60000
+      limit: 100
+    audit:
+      ttl: 60000
+      limit: 10
+  jwt:
+    expires_in: "24h"
+
+ai_worker:
+  host: "0.0.0.0"
+  port: 8000
+  workers: 1
+
+web:
+  port: 3000
+  api_url: "http://localhost:4000"
+
+n8n:
+  enabled: false
+  webhook_url: ""
+  host: "n8n"
+  port: 5678
+
+observability:
+  logging:
+    level: "info"
+    format: "json"
+    sampling_rate: 1.0
+  metrics:
+    enabled: true
+    port: 9090
+    path: "/metrics"
+  tracing:
+    enabled: true
+    endpoint: "http://jaeger:4318"
+    sample_rate: 0.1
+  ragas:
+    enabled: true
+    faithfulness_threshold: 0.85
+    relevancy_threshold: 0.80
+
+resources:
+  limits:
+    db:
+      memory: "2G"
+      cpus: "1.0"
+    ollama:
+      memory: "8G"
+      cpus: "4.0"
+    ai_worker:
+      memory: "4G"
+      cpus: "2.0"
+    api_gateway:
+      memory: "512M"
+      cpus: "0.5"
+    web:
+      memory: "256M"
+      cpus: "0.25"
+  reservations:
+    db:
+      memory: "1G"
+      cpus: "0.5"
+    ollama:
+      memory: "4G"
+      cpus: "2.0"
+    ai_worker:
+      memory: "2G"
+      cpus: "1.0"
+    api_gateway:
+      memory: "256M"
+      cpus: "0.25"
+    web:
+      memory: "128M"
+      cpus: "0.1"
PATCH_EOF

# --- 2. Environnements ---
cat > /tmp/02-env-development.patch << 'PATCH_EOF'
diff --git a/config/environments/development.yaml b/config/environments/development.yaml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/config/environments/development.yaml
@@ -0,0 +1,55 @@
+# Development Environment - Local development with hot reload
+
+extends: "base.yaml"
+
+environment: "development"
+debug: true
+
+database:
+  host: "localhost"
+  password: "supersecret"
+  ssl_mode: "disable"
+  pool_size: 5
+
+llm:
+  provider: "ollama"
+  default_model: "llama3.2"
+  fallback_model: "llama3.2"
+  request_timeout: 120
+
+embeddings:
+  provider: "ollama"
+  model: "nomic-embed-text"
+  dimension: 768
+
+ollama:
+  base_url: "http://localhost:11434"
+
+api_gateway:
+  cors_origins:
+    - "http://localhost:3000"
+    - "http://localhost:4000"
+    - "http://127.0.0.1:3000"
+  rate_limit:
+    default:
+      limit: 1000
+    audit:
+      limit: 100
+
+ai_worker:
+  workers: 1
+  reload: true
+
+web:
+  api_url: "http://localhost:4000"
+
+n8n:
+  enabled: true
+  webhook_url: "http://host.docker.internal:5678/webhook/docuflow-audit"
+
+observability:
+  logging:
+    level: "debug"
+    format: "pretty"
+    sampling_rate: 1.0
+  tracing:
+    sample_rate: 1.0
+  ragas:
+    enabled: false
+
+resources:
+  limits:
+    ai_worker:
+      memory: "2G"
+      cpus: "1.0"
PATCH_EOF

cat > /tmp/03-env-test.patch << 'PATCH_EOF'
diff --git a/config/environments/test.yaml b/config/environments/test.yaml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/config/environments/test.yaml
@@ -0,0 +1,50 @@
+# Test Environment - CI/CD Pipeline
+
+extends: "base.yaml"
+
+environment: "test"
+debug: true
+
+database:
+  host: "localhost"
+  port: 5433
+  name: "docuflow_test"
+  user: "test"
+  password: "test"
+  ssl_mode: "disable"
+  pool_size: 3
+
+llm:
+  provider: "mock"
+  default_model: "mock-model"
+  request_timeout: 5
+
+embeddings:
+  provider: "local"
+  model: "sentence-transformers/all-MiniLM-L6-v2"
+  dimension: 384
+  device: "cpu"
+
+api_gateway:
+  port: 4001
+  rate_limit:
+    default:
+      limit: 10000
+    audit:
+      limit: 1000
+  jwt:
+    secret: "test-jwt-secret-do-not-use-in-prod"
+    expires_in: "1h"
+
+ai_worker:
+  port: 8001
+  workers: 1
+
+web:
+  port: 3001
+  api_url: "http://localhost:4001"
+
+n8n:
+  enabled: false
+
+observability:
+  logging:
+    level: "debug"
+    format: "json"
+  metrics:
+    enabled: false
+  tracing:
+    enabled: false
+  ragas:
+    enabled: true
+    faithfulness_threshold: 0.70
+    relevancy_threshold: 0.65
+
+resources:
+  limits:
+    db:
+      memory: "1G"
+      cpus: "0.5"
+    ai_worker:
+      memory: "2G"
+      cpus: "1.0"
PATCH_EOF

cat > /tmp/04-env-staging.patch << 'PATCH_EOF'
diff --git a/config/environments/staging.yaml b/config/environments/staging.yaml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/config/environments/staging.yaml
@@ -0,0 +1,45 @@
+# Staging Environment - Pre-production validation
+
+extends: "base.yaml"
+
+environment: "staging"
+debug: false
+
+database:
+  host: "staging-db.docuflow.internal"
+  ssl_mode: "require"
+  pool_size: 15
+
+llm:
+  provider: "openrouter"
+  default_model: "nvidia/nemotron-3-ultra"
+  fallback_model: "nvidia/llama-3.1-nemotron-70b-instruct"
+
+embeddings:
+  provider: "local"
+  model: "sentence-transformers/all-MiniLM-L6-v2"
+  dimension: 384
+
+api_gateway:
+  cors_origins:
+    - "https://staging.docuflow.ai"
+  rate_limit:
+    default:
+      limit: 200
+    audit:
+      limit: 20
+
+n8n:
+  enabled: true
+  webhook_url: "https://n8n-staging.docuflow.internal/webhook/docuflow-audit"
+
+observability:
+  logging:
+    level: "info"
+    format: "json"
+  tracing:
+    sample_rate: 0.5
+  ragas:
+    enabled: true
+    faithfulness_threshold: 0.80
+    relevancy_threshold: 0.75
+
+resources:
+  limits:
+    ai_worker:
+      memory: "3G"
+      cpus: "1.5"
PATCH_EOF

cat > /tmp/05-env-production.patch << 'PATCH_EOF'
diff --git a/config/environments/production.yaml b/config/environments/production.yaml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/config/environments/production.yaml
@@ -0,0 +1,50 @@
+# Production Environment - Live traffic
+
+extends: "base.yaml"
+
+environment: "production"
+debug: false
+
+database:
+  host: "prod-db.docuflow.internal"
+  ssl_mode: "verify-full"
+  pool_size: 30
+  max_overflow: 50
+
+llm:
+  provider: "openrouter"
+  default_model: "nvidia/llama-3.1-nemotron-70b-instruct"
+  fallback_model: "nvidia/nemotron-3-ultra"
+  request_timeout: 30
+  max_retries: 3
+
+embeddings:
+  provider: "local"
+  model: "sentence-transformers/all-MiniLM-L6-v2"
+  dimension: 384
+  device: "cuda"
+
+api_gateway:
+  cors_origins:
+    - "https://docuflow.ai"
+    - "https://app.docuflow.ai"
+  rate_limit:
+    default:
+      limit: 100
+    audit:
+      limit: 10
+  jwt:
+    expires_in: "12h"
+
+ai_worker:
+  workers: 4
+
+n8n:
+  enabled: true
+  webhook_url: "https://n8n.docuflow.internal/webhook/docuflow-audit"
+
+observability:
+  logging:
+    level: "warn"
+    format: "json"
+    sampling_rate: 0.1
+  tracing:
+    sample_rate: 0.05
+  ragas:
+    enabled: true
+    faithfulness_threshold: 0.85
+    relevancy_threshold: 0.80
+
+resources:
+  limits:
+    db:
+      memory: "8G"
+      cpus: "4.0"
+    ollama:
+      memory: "16G"
+      cpus: "8.0"
+    ai_worker:
+      memory: "8G"
+      cpus: "4.0"
+    api_gateway:
+      memory: "1G"
+      cpus: "1.0"
+    web:
+      memory: "512M"
+      cpus: "0.5"
PATCH_EOF

# --- 3. Docker Compose & Overrides ---
cat > /tmp/06-docker-compose.patch << 'PATCH_EOF'
diff --git a/docker-compose.yml b/docker-compose.yml
index 1234567..abcdefg 100644
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -1,20 +1,30 @@
 services:
   db:
     image: pgvector/pgvector:0.8.7-pg19-trixie
     container_name: docuflow-db
     restart: unless-stopped
     environment:
-      POSTGRES_USER: ${POSTGRES_USER:-docuflow}
-      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:-supersecret}
-      POSTGRES_DB: ${POSTGRES_DB:-docuflow_db}
+      POSTGRES_USER: ${DOCUFLOW__DATABASE__USER:-docuflow}
+      POSTGRES_PASSWORD_FILE: /run/secrets/db_password
+      POSTGRES_DB: ${DOCUFLOW__DATABASE__NAME:-docuflow_db}
     ports:
       - "5432:5432"
     volumes:
       - postgres_data:/var/lib/postgresql/data
       - ./init.sql:/docker-entrypoint-initdb.d/init.sql
     healthcheck:
       test: ["CMD-SHELL", "pg_isready -U docuflow -d docuflow_db"]
       interval: 5s
       timeout: 5s
       retries: 5
+    deploy:
+      resources:
+        limits:
+          memory: 2G
+          cpus: '1.0'
+        reservations:
+          memory: 1G
+          cpus: '0.5'
+    secrets:
+      - db_password
 
   ollama:
     image: ollama/ollama:latest
     container_name: docuflow-ollama
     restart: unless-stopped
     ports:
       - "11434:11434"
     volumes:
       - ollama_data:/root/.ollama
+    deploy:
+      resources:
+        limits:
+          memory: 8G
+          cpus: '4.0'
+        reservations:
+          memory: 4G
+          cpus: '2.0'
 
   ai-worker:
     build:
       context: ./apps/ai-worker
       dockerfile: Dockerfile
     container_name: docuflow-ai-worker
     restart: unless-stopped
-    environment:
-      DATABASE_URL: postgresql://${POSTGRES_USER:-docuflow}:${POSTGRES_PASSWORD:-supersecret}@db:5432/${POSTGRES_DB:-docuflow_db}
-      OPENAI_API_KEY: ${OPENAI_API_KEY}
-      OLLAMA_BASE_URL: http://ollama:11434
-      OTEL_EXPORTER_OTLP_ENDPOINT: http://jaeger:4317
-      OTEL_SERVICE_NAME: docuflow-ai-worker
-      LOG_LEVEL: info
+    env_file:
+      - .env.local
+    environment:
+      DOCUFLOW__ENVIRONMENT: ${ENVIRONMENT:-development}
+      DOCUFLOW__DATABASE__HOST: db
+      DOCUFLOW__DATABASE__PASSWORD_FILE: /run/secrets/ai_worker_db_password
+      DOCUFLOW__LLM__PROVIDER: ${DOCUFLOW__LLM__PROVIDER:-openrouter}
+      DOCUFLOW__LLM__API_KEY_FILE: /run/secrets/openrouter_api_key
+      DOCUFLOW__LLM__BASE_URL: ${DOCUFLOW__LLM__BASE_URL:-https://openrouter.ai/api/v1}
+      DOCUFLOW__OLLAMA__BASE_URL: http://ollama:11434
+      OTEL_EXPORTER_OTLP_ENDPOINT: http://jaeger:4317
+      OTEL_SERVICE_NAME: docuflow-ai-worker
+      LOG_LEVEL: info
+      DEBUG: "false"
     ports:
       - "8000:8000"
     volumes:
       - shared_uploads:/app/uploads
     depends_on:
       db:
         condition: service_healthy
     logging:
       driver: "json-file"
       options:
         max-size: "10m"
         max-file: "3"
+    deploy:
+      resources:
+        limits:
+          memory: 4G
+          cpus: '2.0'
+        reservations:
+          memory: 2G
+          cpus: '1.0'
+    secrets:
+      - openrouter_api_key
+      - ai_worker_db_password
 
   api-gateway:
     build:
       context: ./apps/api-gateway
       dockerfile: Dockerfile
     container_name: docuflow-api
     restart: unless-stopped
-    environment:
-      DATABASE_URL: postgresql://${POSTGRES_USER:-docuflow}:${POSTGRES_PASSWORD:-supersecret}@db:5432/${POSTGRES_DB:-docuflow_db}
-      AI_WORKER_URL: http://ai-worker:8000
-      N8N_WEBHOOK_URL: ${N8N_WEBHOOK_URL}
-      JWT_SECRET: ${JWT_SECRET:-dev_jwt_secret}
-      OTEL_EXPORTER_OTLP_ENDPOINT: http://jaeger:4318
-      OTEL_SERVICE_NAME: docuflow-api-gateway
-      LOG_LEVEL: info
+    env_file:
+      - .env.local
+    environment:
+      DOCUFLOW__ENVIRONMENT: ${ENVIRONMENT:-development}
+      DOCUFLOW__DATABASE__HOST: db
+      DOCUFLOW__DATABASE__PASSWORD_FILE: /run/secrets/api_gateway_db_password
+      DOCUFLOW__AI_WORKER__URL: http://ai-worker:8000
+      DOCUFLOW__N8N__WEBHOOK_URL: ${DOCUFLOW__N8N__WEBHOOK_URL:-}
+      DOCUFLOW__JWT__SECRET_FILE: /run/secrets/jwt_secret
+      OTEL_EXPORTER_OTLP_ENDPOINT: http://jaeger:4318
+      OTEL_SERVICE_NAME: docuflow-api-gateway
+      LOG_LEVEL: info
     ports:
       - "4000:4000"
     volumes:
       - shared_uploads:/app/uploads
     depends_on:
       db:
         condition: service_healthy
       ai-worker:
         condition: service_started
     logging:
       driver: "json-file"
       options:
         max-size: "10m"
         max-file: "3"
+    deploy:
+      resources:
+        limits:
+          memory: 512M
+          cpus: '0.5'
+        reservations:
+          memory: 256M
+          cpus: '0.25'
+    secrets:
+      - jwt_secret
+      - api_gateway_db_password
+      - openrouter_api_key
 
   web:
     build:
       context: ./apps/web
       dockerfile: Dockerfile
     container_name: docuflow-web
     restart: unless-stopped
-    environment:
-      NEXT_PUBLIC_API_URL: http://localhost:4000
+    env_file:
+      - .env.local
+    environment:
+      DOCUFLOW__ENVIRONMENT: ${ENVIRONMENT:-development}
+      DOCUFLOW__WEB__API_URL: ${DOCUFLOW__WEB__API_URL:-http://localhost:4000}
     ports:
       - "3000:3000"
     depends_on:
       - api-gateway
+    deploy:
+      resources:
+        limits:
+          memory: 256M
+          cpus: '0.25'
+        reservations:
+          memory: 128M
+          cpus: '0.1'
 
   prometheus:
     image: prom/prometheus:v3.16.0
     container_name: docuflow-prometheus
     restart: unless-stopped
     volumes:
       - ./monitoring/prometheus.yml:/etc/prometheus/prometheus.yml
       - prometheus_data:/prometheus
     ports:
       - "9090:9090"
 
   loki:
     image: grafana/loki:3.4.2
     container_name: docuflow-loki
     restart: unless-stopped
     ports:
       - "3100:3100"
     volumes:
       - loki_data:/loki
 
   promtail:
     image: grafana/promtail:3.4.2
     container_name: docuflow-promtail
     restart: unless-stopped
     volumes:
       - /var/lib/docker/containers:/var/lib/docker/containers:ro
       - /var/run/docker.sock:/var/run/docker.sock
       - ./monitoring/promtail-config.yml:/etc/promtail/config.yml
     command: -config.file=/etc/promtail/config.yml
     depends_on:
       - loki
 
   jaeger:
     image: jaegertracing/all-in-one:1.65.0
     container_name: docuflow-jaeger
     restart: unless-stopped
     environment:
       COLLECTOR_OTLP_ENABLED: "true"
     ports:
       - "16686:16686"
       - "4317:4317"
       - "4318:4318"
 
   grafana:
     image: grafana/grafana:13.3.2
     container_name: docuflow-grafana
     restart: unless-stopped
     environment:
       GF_SECURITY_ADMIN_USER: ${GRAFANA_USER:-admin}
       GF_SECURITY_ADMIN_PASSWORD: ${GRAFANA_PASSWORD:-admin}
     ports:
       - "3001:3000"
     volumes:
       - grafana_data:/var/lib/grafana
     depends_on:
       - prometheus
       - loki
       - jaeger
 
   n8n:
     image: n8nio/n8n:latest
     container_name: docuflow-n8n
     restart: unless-stopped
     profiles: ["optional"]
     ports:
       - "5678:5678"
     environment:
       - N8N_BASIC_AUTH_ACTIVE=true
       - N8N_BASIC_AUTH_USER=${N8N_USER:-admin}
       - N8N_BASIC_AUTH_PASSWORD=${N8N_PASSWORD:-changeme}
       - WEBHOOK_URL=http://n8n:5678/
       - GENERIC_TIMEZONE=Europe/Paris
       - N8N_HOST=0.0.0.0
       - N8N_PORT=5678
       - N8N_PROTOCOL=http
     volumes:
       - n8n_data:/home/node/.n8n
     healthcheck:
       test: ["CMD", "curl", "-f", "http://localhost:5678/healthz"]
       interval: 10s
       timeout: 5s
       retries: 5
     logging:
       driver: "json-file"
       options:
         max-size: "10m"
         max-file: "3"
 
 volumes:
   postgres_data:
   ollama_data:
   shared_uploads:
   prometheus_data:
   loki_data:
   grafana_data:
   n8n_data:
 
 secrets:
   openrouter_api_key:
     external: true
   db_password:
     external: true
   ai_worker_db_password:
     external: true
   api_gateway_db_password:
     external: true
   jwt_secret:
     external: true
PATCH_EOF

cat > /tmp/07-docker-compose-dev.patch << 'PATCH_EOF'
diff --git a/docker-compose.dev.yml b/docker-compose.dev.yml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/docker-compose.dev.yml
@@ -0,0 +1,55 @@
+# Development override - Local development with hot reload
+# Usage: ENVIRONMENT=development docker compose -f docker-compose.yml -f docker-compose.dev.yml up
+
+services:
+  db:
+    ports:
+      - "5432:5432"
+    environment:
+      POSTGRES_PASSWORD: supersecret
+    secrets: []
+
+  ollama:
+    ports:
+      - "11434:11434"
+    volumes:
+      - ollama_data:/root/.ollama
+      - ./models:/models
+
+  ai-worker:
+    build:
+      context: ./apps/ai-worker
+      dockerfile: Dockerfile.dev
+    volumes:
+      - ./apps/ai-worker/app:/app/app
+      - shared_uploads:/app/uploads
+    environment:
+      DOCUFLOW__ENVIRONMENT: development
+      DOCUFLOW__DATABASE__HOST: host.docker.internal
+      DOCUFLOW__DATABASE__PASSWORD: supersecret
+      DOCUFLOW__LLM__PROVIDER: ollama
+      DOCUFLOW__OLLAMA__BASE_URL: http://host.docker.internal:11434
+      DOCUFLOW__EMBEDDINGS__PROVIDER: ollama
+      DOCUFLOW__EMBEDDINGS__MODEL: nomic-embed-text
+      DOCUFLOW__DEBUG: "true"
+    secrets: []
+    command: uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
+
+  api-gateway:
+    build:
+      context: ./apps/api-gateway
+      dockerfile: Dockerfile.dev
+    volumes:
+      - ./apps/api-gateway/src:/app/src
+    environment:
+      DOCUFLOW__ENVIRONMENT: development
+      DOCUFLOW__DATABASE__HOST: host.docker.internal
+      DOCUFLOW__DATABASE__PASSWORD: supersecret
+      DOCUFLOW__API_GATEWAY__CORS_ORIGINS: '["http://localhost:3000","http://localhost:4000"]'
+      DOCUFLOW__DEBUG: "true"
+    secrets: []
+    command: npm run start:dev
+
+  web:
+    build:
+      context: ./apps/web
+      dockerfile: Dockerfile.dev
+    volumes:
+      - ./apps/web/src:/app/src
+      - ./apps/web/public:/app/public
+    environment:
+      DOCUFLOW__ENVIRONMENT: development
+      DOCUFLOW__WEB__API_URL: http://localhost:4000
+      NEXT_PUBLIC_API_URL: http://localhost:4000
+    secrets: []
+    command: npm run dev
+
+  n8n:
+    profiles: ["optional"]
+    environment:
+      N8N_BASIC_AUTH_PASSWORD: changeme
+    secrets: []
+
+secrets: []
PATCH_EOF

cat > /tmp/08-docker-compose-staging.patch << 'PATCH_EOF'
diff --git a/docker-compose.staging.yml b/docker-compose.staging.yml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/docker-compose.staging.yml
@@ -0,0 +1,30 @@
+# Staging override - Pre-production
+# Usage: ENVIRONMENT=staging docker compose -f docker-compose.yml -f docker-compose.staging.yml up -d
+
+services:
+  db:
+    deploy:
+      resources:
+        limits:
+          memory: 4G
+          cpus: '2.0'
+
+  ai-worker:
+    deploy:
+      replicas: 2
+      resources:
+        limits:
+          memory: 3G
+          cpus: '1.5'
+    environment:
+      DOCUFLOW__ENVIRONMENT: staging
+      DOCUFLOW__AI_WORKER__WORKERS: 2
+
+  api-gateway:
+    deploy:
+      replicas: 2
+    environment:
+      DOCUFLOW__ENVIRONMENT: staging
+
+  web:
+    deploy:
+      replicas: 2
+    environment:
+      DOCUFLOW__ENVIRONMENT: staging
+      DOCUFLOW__WEB__API_URL: https://api-staging.docuflow.ai
+
+  n8n:
+    profiles: ["optional"]
+    deploy:
+      replicas: 1
PATCH_EOF

cat > /tmp/09-docker-compose-prod.patch << 'PATCH_EOF'
diff --git a/docker-compose.prod.yml b/docker-compose.prod.yml
new file mode 100644
index 0000000..abcdefg
--- /dev/null
+++ b/docker-compose.prod.yml
@@ -0,0 +1,45 @@
+# Production override - High availability
+# Usage: ENVIRONMENT=production docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d
+# Requires: Docker Swarm mode (docker swarm init) + secrets pre-created
+
+services:
+  db:
+    deploy:
+      replicas: 1
+      resources:
+        limits:
+          memory: 8G
+          cpus: '4.0'
+      placement:
+        constraints:
+          - node.role == manager
+
+  ollama:
+    deploy:
+      replicas: 2
+      resources:
+        limits:
+          memory: 16G
+          cpus: '8.0'
+      placement:
+        constraints:
+          - node.labels.gpu == true
+
+  ai-worker:
+    deploy:
+      replicas: 4
+      resources:
+        limits:
+          memory: 8G
+          cpus: '4.0'
+      update_config:
+        parallelism: 1
+        delay: 30s
+        failure_action: rollback
+      rollback_config:
+        parallelism: 1
+        delay: 10s
+      healthcheck:
+        test: ["CMD", "curl", "-f", "http://localhost:8000/health"]
+        interval: 10s
+        timeout: 5s
+        retries: 3
+        start_period: 30s
+    environment:
+      DOCUFLOW__ENVIRONMENT: production
+      DOCUFLOW__AI_WORKER__WORKERS: 4
+
+  api-gateway:
+    deploy:
+      replicas: 3
+      resources:
+        limits:
+          memory: 1G
+          cpus: '1.0'
+      update_config:
+        parallelism: 2
+        delay: 10s
+    environment:
+      DOCUFLOW__ENVIRONMENT: production
+
+  web:
+    deploy:
+      replicas: 3
+      resources:
+        limits:
+          memory: 512M
+          cpus: '0.5'
+    environment:
+      DOCUFLOW__ENVIRONMENT: production
+      DOCUFLOW__WEB__API_URL: https://api.docuflow.ai
+
+  n8n:
+    profiles: ["optional"]
+    deploy:
+      replicas: 2
+      resources:
+        limits:
+          memory: 2G
+          cpus: '1.0'
PATCH_EOF

# --- 4. Init SQL ---
cat > /tmp/10-init-sql.patch << 'PATCH_EOF'
diff --git a/init.sql b/init.sql
index 1234567..abcdefg 100644
--- a/init.sql
+++ b/init.sql
@@ -1,2 +1,10 @@
 CREATE EXTENSION IF NOT EXISTS vector;
 CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
+
+-- HNSW index for pgvector (requires pgvector 0.5.0+)
+-- Run AFTER data ingestion for best build performance
+-- CREATE INDEX IF NOT EXISTS "DocumentChunk_embedding_hnsw_idx" 
+-- ON "DocumentChunk" USING hnsw (embedding vector_cosine_ops)
+-- WITH (m = 16, ef_construction = 64);
+
+-- For immediate use with smaller datasets, use IVFFLAT:
+CREATE INDEX IF NOT EXISTS "DocumentChunk_embedding_ivfflat_idx" 
+ON "DocumentChunk" USING ivfflat (embedding vector_cosine_ops)
+WITH (lists = 100);
PATCH_EOF

# --- 5. .env.example ---
cat > /tmp/11-env-example.patch << 'PATCH_EOF'
diff --git a/.env.example b/.env.example
index 1234567..abcdefg 100644
--- a/.env.example
+++ b/.env.example
@@ -1,13 +1,10 @@
-# Single .env - REPLACED by config/environments/
+# NE PAS UTILISER DIRECTEMENT - Utilisez config/environments/{development,staging,production}.yaml
+# Ce fichier est gardé uniquement pour compatibilité docker-compose legacy
 POSTGRES_USER=docuflow
 POSTGRES_PASSWORD=supersecret
 POSTGRES_DB=docuflow_db
 
-OPENAI_API_KEY=sk-votre-cle-api-ici
+# OpenRouter (remplace OpenAI) - GRATUIT pour modèles NVIDIA
+OPENROUTER_API_KEY=sk-or-votre-cle-openrouter-ici
+OPENROUTER_BASE_URL=https://openrouter.ai/api/v1
+OPENROUTER_HTTP_REFERER=http://localhost:3000
+OPENROUTER_APP_TITLE=DocuFlow AI
 N8N_WEBHOOK_URL=http://localhost:5678/webhook/docuflow-audit
 JWT_SECRET=dev_jwt_secret_change_me
 
 GRAFANA_USER=admin
 GRAFANA_PASSWORD=admin
+
+# n8n (optionnel - activez avec: docker compose --profile optional up -d n8n)
+N8N_WEBHOOK_URL=http://n8n:5678/webhook/docuflow-audit
+N8N_USER=admin
+N8N_PASSWORD=changeme_securisez_moi
PATCH_EOF

# --- APPLICATION ---
echo "📦 Application des patches de base..."
for patch in /tmp/01-config-base.patch /tmp/02-env-development.patch /tmp/03-env-test.patch /tmp/04-env-staging.patch /tmp/05-env-production.patch; do
    apply_patch "$(basename $patch)" "$patch"
done

echo "📦 Application Docker Compose..."
for patch in /tmp/06-docker-compose.patch /tmp/07-docker-compose-dev.patch /tmp/08-docker-compose-staging.patch /tmp/09-docker-compose-prod.patch; do
    apply_patch "$(basename $patch)" "$patch"
done

echo "📦 Application Init SQL & .env.example..."
apply_patch "init-sql" /tmp/10-init-sql.patch
apply_patch "env-example" /tmp/11-env-example.patch

echo "✅ Base infrastructure appliquée"
