import pytest
import pytest_asyncio
from unittest.mock import AsyncMock, MagicMock, patch
from app.agents.audit_graph import AuditGraph, AuditState, AuditStep
from app.rag.pipeline import RAGPipeline, RetrievedChunk, LLMAgent


class TestAuditGraph:
    """Integration tests for AuditGraph workflow."""
    
    @pytest.fixture
    def mock_rag_pipeline(self):
        pipeline = AsyncMock(spec=RAGPipeline)
        pipeline.retrieve = AsyncMock(return_value=[
            RetrievedChunk(
                chunk_id="chunk-1",
                content="Invoice total: 1500 EUR",
                page_number=1,
                similarity=0.9,
                metadata={},
            ),
            RetrievedChunk(
                chunk_id="chunk-2",
                content="Payment terms: 30 days",
                page_number=1,
                similarity=0.8,
                metadata={},
            ),
        ])
        return pipeline
    
    @pytest.fixture
    def mock_llm_agent(self):
        agent = AsyncMock(spec=LLMAgent)
        agent.extract_structured = AsyncMock(return_value={
            "total_amount": 1500.0,
            "currency": "EUR",
            "anomalies_detected": ["Unusual payment terms"],
            "requires_human_review": True,
        })
        agent.synthesize_audit = AsyncMock(return_value="Audit completed. Found anomalies in payment terms.")
        return agent
    
    @pytest.fixture
    def audit_graph(self, mock_rag_pipeline, mock_llm_agent):
        return AuditGraph(mock_rag_pipeline, mock_llm_agent)
    
    @pytest.mark.asyncio
    async def test_full_audit_workflow(self, audit_graph, mock_rag_pipeline, mock_llm_agent):
        """Test complete audit workflow execution."""
        events = []
        async for event in audit_graph.execute(
            document_id="doc-123",
            prompt="Extract total amount and check for anomalies",
            privacy_mode=False,
            trace_id="trace-456",
        ):
            events.append(event)
        
        # Verify all steps executed
        steps = [e.get("step") for e in events]
        assert "retrieve" in steps
        assert "extract_structured" in steps
        assert "synthesize_audit" in steps
        assert "completed" in steps
        
        # Verify retrieve step data
        retrieve_event = next(e for e in events if e["step"] == "retrieve")
        assert "retrieved_chunks" in retrieve_event["data"]
        assert len(retrieve_event["data"]["retrieved_chunks"]) == 2
        
        # Verify extract step data
        extract_event = next(e for e in events if e["step"] == "extract_structured")
        assert "structured_data" in extract_event["data"]
        assert extract_event["data"]["structured_data"]["total_amount"] == 1500.0
        assert extract_event["data"]["structured_data"]["currency"] == "EUR"
        
        # Verify synthesize step data
        synthesize_event = next(e for e in events if e["step"] == "synthesize_audit")
        assert "summary" in synthesize_event["data"]
        
        # Verify mocks called correctly
        mock_rag_pipeline.retrieve.assert_called_once_with(
            "doc-123",
            "Extract total amount and check for anomalies",
        )
        mock_llm_agent.extract_structured.assert_called_once()
        mock_llm_agent.synthesize_audit.assert_called_once()
    
    @pytest.mark.asyncio
    async def test_audit_workflow_with_error_retrieval(self, audit_graph, mock_rag_pipeline):
        """Test audit workflow handles retrieval errors."""
        mock_rag_pipeline.retrieve = AsyncMock(side_effect=Exception("Database connection failed"))
        
        events = []
        async for event in audit_graph.execute(
            document_id="doc-123",
            prompt="Test prompt",
            privacy_mode=False,
            trace_id="trace-456",
        ):
            events.append(event)
        
        # Should have error event
        error_event = next((e for e in events if e.get("step") == "error"), None)
        assert error_event is not None
        assert "Database connection failed" in error_event["message"]
    
    @pytest.mark.asyncio
    async def test_audit_workflow_with_error_extraction(self, audit_graph, mock_llm_agent):
        """Test audit workflow handles extraction errors."""
        mock_llm_agent.extract_structured = AsyncMock(side_effect=Exception("LLM API error"))
        
        events = []
        async for event in audit_graph.execute(
            document_id="doc-123",
            prompt="Test prompt",
            privacy_mode=False,
            trace_id="trace-456",
        ):
            events.append(event)
        
        error_event = next((e for e in events if e.get("step") == "error"), None)
        assert error_event is not None
        assert "LLM API error" in error_event["message"]
    
    @pytest.mark.asyncio
    async def test_audit_workflow_privacy_mode(self, audit_graph, mock_llm_agent):
        """Test audit workflow respects privacy mode."""
        events = []
        async for event in audit_graph.execute(
            document_id="doc-123",
            prompt="Test prompt",
            privacy_mode=True,
            trace_id="trace-456",
        ):
            events.append(event)
        
        # Verify privacy_mode passed to LLM agent
        mock_llm_agent.extract_structured.assert_called_once()
        call_kwargs = mock_llm_agent.extract_structured.call_args.kwargs
        assert call_kwargs["privacy_mode"] is True
    
    @pytest.mark.asyncio
    async def test_retrieve_node_updates_state(self, audit_graph):
        """Test retrieve node correctly updates state."""
        initial_state = AuditState(
            document_id="doc-123",
            prompt="Test",
            privacy_mode=False,
            trace_id="trace-1",
        )
        
        result_state = await audit_graph._retrieve_node(initial_state)
        
        assert result_state.current_step == AuditStep.EXTRACT_STRUCTURED
        assert len(result_state.retrieved_chunks) == 2
        assert result_state.error is None
    
    @pytest.mark.asyncio
    async def test_extract_structured_node_updates_state(self, audit_graph):
        """Test extract structured node correctly updates state."""
        initial_state = AuditState(
            document_id="doc-123",
            prompt="Test",
            privacy_mode=False,
            trace_id="trace-1",
            retrieved_chunks=[
                RetrievedChunk("chunk-1", "Content", 1, 0.9, {}),
            ],
        )
        
        result_state = await audit_graph._extract_structured_node(initial_state)
        
        assert result_state.current_step == AuditStep.SYNTHESIZE_AUDIT
        assert result_state.structured_data["total_amount"] == 1500.0
        assert result_state.error is None
    
    @pytest.mark.asyncio
    async def test_synthesize_audit_node_updates_state(self, audit_graph):
        """Test synthesize audit node correctly updates state."""
        initial_state = AuditState(
            document_id="doc-123",
            prompt="Test",
            privacy_mode=False,
            trace_id="trace-1",
            retrieved_chunks=[RetrievedChunk("chunk-1", "Content", 1, 0.9, {})],
            structured_data={"total_amount": 1500, "currency": "EUR"},
        )
        
        result_state = await audit_graph._synthesize_audit_node(initial_state)
        
        assert result_state.current_step == AuditStep.COMPLETED
        assert result_state.completed is True
        assert "Audit completed" in result_state.summary
        assert result_state.error is None


class TestAuditState:
    """Tests for AuditState dataclass."""
    
    def test_initial_state(self):
        state = AuditState(
            document_id="doc-1",
            prompt="Test",
            privacy_mode=False,
            trace_id="trace-1",
        )
        
        assert state.document_id == "doc-1"
        assert state.current_step == AuditStep.RETRIEVE
        assert state.completed is False
        assert state.error is None
        assert len(state.retrieved_chunks) == 0
        assert state.structured_data == {}


if __name__ == "__main__":
    pytest.main([__file__, "-v"])