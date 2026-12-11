import asyncio
import uuid
import logging
from contextlib import asynccontextmanager
from typing import AsyncGenerator, Optional

from fastapi import FastAPI, HTTPException, Request, Response, BackgroundTasks
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
import uvicorn

from app.core.config import settings
from app.core.observability import setup_logging, get_logger, metrics
from app.rag.pipeline import RAGPipeline, LLMAgent
from app.agents.audit_graph import AuditGraph, get_audit_graph

# Setup logging
setup_logging()
logger = get_logger(__name__)

# Global instances
rag_pipeline: Optional[RAGPipeline] = None
llm_agent: Optional[LLMAgent] = None
audit_graph: Optional[AuditGraph] = None


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
    """Application lifespan manager."""
    global rag_pipeline, llm_agent, audit_graph
    
    logger.info("Starting AI Worker", version=settings.app_version)
    
    # Initialize pipeline
    rag_pipeline = RAGPipeline()
    await rag_pipeline.initialize_db()
    
    # Initialize LLM agent
    llm_agent = LLMAgent(rag_pipeline)
    
    # Initialize audit graph
    audit_graph = get_audit_graph(rag_pipeline, llm_agent)
    
    logger.info("AI Worker started successfully")
    
    yield
    
    # Cleanup
    logger.info("Shutting down AI Worker")
    await rag_pipeline.close()
    logger.info("AI Worker shutdown complete")


app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    description="DocuFlow AI Worker - Autonomous Document Audit & RAG Pipeline",
    lifespan=lifespan,
)

# CORS
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# Request/Response Models
class IngestRequest(BaseModel):
    document_id: str = Field(..., description="Document UUID")
    file_path: str = Field(..., description="Path to PDF file")
    privacy_mode: bool = Field(default=False, description="Use local Ollama")


class IngestResponse(BaseModel):
    chunks_indexed: int


class AuditStreamRequest(BaseModel):
    document_id: str = Field(..., description="Document UUID")
    prompt: str = Field(..., description="Audit instruction")
    privacy_mode: bool = Field(default=False, description="Use local Ollama")


class HealthResponse(BaseModel):
    status: str
    version: str
    components: dict


# Routes
@app.get("/health", response_model=HealthResponse)
async def health_check():
    """Health check endpoint."""
    return HealthResponse(
        status="healthy",
        version=settings.app_version,
        components={
            "database": "connected" if rag_pipeline and rag_pipeline.db_pool else "disconnected",
            "openai": "configured" if settings.openai_api_key else "not_configured",
            "ollama": "available",
        }
    )


@app.get("/metrics")
async def get_metrics():
    """Prometheus-compatible metrics endpoint."""
    return metrics.get_metrics()


@app.post("/ingest", response_model=IngestResponse)
async def ingest_document(request: IngestRequest):
    """
    Ingest a PDF document: extract, chunk, embed, and store.
    """
    try:
        chunks_indexed = await rag_pipeline.ingest_document(
            request.document_id,
            request.file_path,
            request.privacy_mode,
        )
        return IngestResponse(chunks_indexed=chunks_indexed)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="PDF file not found")
    except Exception as e:
        logger.error("Ingestion failed", document_id=request.document_id, error=str(e))
        raise HTTPException(status_code=500, detail=f"Ingestion failed: {str(e)}")


@app.post("/audit/stream")
async def stream_audit(request: AuditStreamRequest):
    """
    Execute audit workflow with SSE streaming.
    """
    trace_id = str(uuid.uuid4())
    
    # Check guardrails on prompt
    from app.core.guardrails import check_prompt
    guardrail_result = check_prompt(request.prompt)
    if not guardrail_result.is_safe:
        logger.warning("Audit blocked by guardrails", trace_id=trace_id, warnings=guardrail_result.warnings)
        raise HTTPException(status_code=400, detail="Prompt rejected by safety guardrails")
    
    async def event_generator():
        try:
            async for event in audit_graph.execute(
                request.document_id,
                guardrail_result.masked_text,
                request.privacy_mode,
                trace_id,
            ):
                yield f"data: {event}\n\n"
        except Exception as e:
            logger.error("Audit stream error", trace_id=trace_id, error=str(e))
            yield f"data: {{\"step\": \"error\", \"message\": \"{str(e)}\"}}\n\n"
    
    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


# Guardrails endpoint for testing
class GuardrailCheckRequest(BaseModel):
    text: str


class GuardrailCheckResponse(BaseModel):
    is_safe: bool
    pii_detected: int
    injection_detected: bool
    masked_text: str
    warnings: list


@app.post("/guardrails/check", response_model=GuardrailCheckResponse)
async def check_guardrails(request: GuardrailCheckRequest):
    """Check text against guardrails."""
    from app.core.guardrails import check_prompt
    result = check_prompt(request.text)
    return GuardrailCheckResponse(
        is_safe=result.is_safe,
        pii_detected=len(result.pii_matches),
        injection_detected=result.injection_detected,
        masked_text=result.masked_text,
        warnings=result.warnings,
    )


if __name__ == "__main__":
    uvicorn.run(
        "app.main:app",
        host="0.0.0.0",
        port=8000,
        reload=settings.debug,
        log_level=settings.log_level.lower(),
    )