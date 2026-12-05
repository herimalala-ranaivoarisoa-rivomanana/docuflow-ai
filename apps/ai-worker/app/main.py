import json
import time
from typing import AsyncGenerator
from fastapi import FastAPI, HTTPException
from fastapi.responses import StreamingResponse
from pydantic import BaseModel
from prometheus_fastapi_instrumentator import Instrumentator
from app.core.config import settings
from app.core.guardrails import guardrails
from app.core.observability import configure_logging, logger, AGENT_EXECUTION_HISTOGRAM
from app.rag.pipeline import rag_pipeline
from app.agents.audit_graph import audit_agent

configure_logging(settings.log_level)

app = FastAPI(title="DocuFlow AI Worker", version="1.0.0")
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
            yield f"data: {json.dumps({'step': 'completed', 'latency_seconds': round(elapsed, 3)})}\n\n"

        except Exception as exc:
            logger.error("agent_stream_failed", error=str(exc))
            yield f"data: {json.dumps({'step': 'error', 'message': str(exc)})}\n\n"

    return StreamingResponse(event_generator(), media_type="text/event-stream")
