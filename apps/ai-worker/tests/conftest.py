import pytest
import pytest_asyncio
from unittest.mock import AsyncMock, MagicMock
from app.core.config import Settings
from app.rag.pipeline import RAGPipeline
from app.agents.audit_graph import AuditGraph
from app.core.guardrails import GuardrailsEngine


@pytest.fixture(scope="session")
def event_loop():
    """Create event loop for async tests."""
    import asyncio
    loop = asyncio.new_event_loop()
    yield loop
    loop.close()


@pytest.fixture
def mock_settings():
    """Mock settings for testing."""
    return Settings(
        openai_api_key="test-key",
        ollama_base_url="http://localhost:11434",
        database_url="postgresql://test:test@localhost:5432/test",
        debug=True,
        log_level="DEBUG",
    )


@pytest.fixture
def guardrails_engine():
    """Guardrails engine instance for testing."""
    return GuardrailsEngine()


@pytest.fixture
def mock_rag_pipeline():
    """Mock RAG pipeline for testing."""
    pipeline = AsyncMock(spec=RAGPipeline)
    pipeline.retrieve = AsyncMock(return_value=[])
    pipeline.generate_embeddings = AsyncMock(return_value=[[0.1] * 1536])
    pipeline.store_chunks = AsyncMock(return_value=0)
    pipeline.ingest_document = AsyncMock(return_value=0)
    return pipeline


@pytest.fixture
def mock_llm_agent():
    """Mock LLM agent for testing."""
    agent = AsyncMock()
    agent.extract_structured = AsyncMock(return_value={
        "total_amount": 1000.0,
        "currency": "EUR",
        "anomalies_detected": [],
        "requires_human_review": False,
    })
    agent.synthesize_audit = AsyncMock(return_value="Test audit summary")
    return agent


@pytest.fixture
def audit_graph(mock_rag_pipeline, mock_llm_agent):
    """Audit graph instance for testing."""
    return AuditGraph(mock_rag_pipeline, mock_llm_agent)


# Pytest configuration
def pytest_configure(config):
    config.addinivalue_line("markers", "unit: Unit tests")
    config.addinivalue_line("markers", "integration: Integration tests")
    config.addinivalue_line("markers", "slow: Slow tests")


# Async test utilities
@pytest.fixture
async def async_client():
    """Async HTTP client for testing."""
    from httpx import AsyncClient
    async with AsyncClient(base_url="http://localhost:8000") as client:
        yield client