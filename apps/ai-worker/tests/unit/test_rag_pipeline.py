import pytest
import pytest_asyncio
from unittest.mock import AsyncMock, MagicMock, patch, AsyncIterator
from app.rag.pipeline import RAGPipeline, DocumentChunk, RetrievedChunk


class TestRAGPipeline:
    """Unit tests for RAGPipeline."""
    
    @pytest.fixture
    def pipeline(self):
        with patch("app.rag.pipeline.settings") as mock_settings:
            mock_settings.openai_api_key = "test-key"
            mock_settings.ollama_base_url = "http://localhost:11434"
            mock_settings.embedding_model = "text-embedding-3-small"
            mock_settings.embedding_dimension = 1536
            mock_settings.chunk_size = 1000
            mock_settings.chunk_overlap = 200
            mock_settings.top_k = 5
            mock_settings.similarity_threshold = 0.7
            mock_settings.default_llm_provider = "openai"
            
            pipeline = RAGPipeline()
            pipeline.openai_client = AsyncMock()
            pipeline.ollama_client = AsyncMock()
            pipeline.db_pool = AsyncMock()
            return pipeline
    
    def test_chunk_text(self, pipeline):
        """Test text chunking with overlap."""
        pages = [{
            "page_number": 1,
            "content": "A" * 2500,  # 2500 chars
            "metadata": {"char_count": 2500},
        }]
        
        chunks = pipeline.chunk_text(pages, "doc-123")
        
        # With chunk_size=1000, overlap=200, 2500 chars should produce ~3 chunks
        assert len(chunks) >= 2
        assert all(c.document_id == "doc-123" for c in chunks)
        assert all(c.page_number == 1 for c in chunks)
        
        # Check overlap
        if len(chunks) >= 2:
            # Second chunk should start before first chunk ends
            assert chunks[1].metadata["chunk_start"] < chunks[0].metadata["chunk_end"]
    
    def test_chunk_text_multiple_pages(self, pipeline):
        """Test chunking across multiple pages."""
        pages = [
            {"page_number": 1, "content": "Page 1 content " * 50, "metadata": {}},
            {"page_number": 2, "content": "Page 2 content " * 50, "metadata": {}},
        ]
        
        chunks = pipeline.chunk_text(pages, "doc-123")
        
        assert len(chunks) > 0
        page_numbers = {c.page_number for c in chunks}
        assert page_numbers == {1, 2}
    
    def test_chunk_text_empty_content(self, pipeline):
        """Test chunking with empty content."""
        pages = [
            {"page_number": 1, "content": "", "metadata": {}},
            {"page_number": 2, "content": "   ", "metadata": {}},
        ]
        
        chunks = pipeline.chunk_text(pages, "doc-123")
        assert len(chunks) == 0
    
    @pytest.mark.asyncio
    async def test_generate_openai_embeddings(self, pipeline):
        """Test OpenAI embedding generation."""
        mock_response = AsyncMock()
        mock_response.data = [
            MagicMock(embedding=[0.1] * 1536),
            MagicMock(embedding=[0.2] * 1536),
        ]
        pipeline.openai_client.embeddings.create = AsyncMock(return_value=mock_response)
        
        embeddings = await pipeline._generate_openai_embeddings(["text1", "text2"])
        
        assert len(embeddings) == 2
        assert len(embeddings[0]) == 1536
        pipeline.openai_client.embeddings.create.assert_called_once()
    
    @pytest.mark.asyncio
    async def test_generate_ollama_embeddings(self, pipeline):
        """Test Ollama embedding generation."""
        mock_response = AsyncMock()
        mock_response.raise_for_status = MagicMock()
        mock_response.json = MagicMock(return_value={"embedding": [0.1] * 1536})
        
        pipeline.ollama_client.post = AsyncMock(return_value=mock_response)
        
        embeddings = await pipeline._generate_ollama_embeddings(["text1"])
        
        assert len(embeddings) == 1
        assert len(embeddings[0]) == 1536
        assert pipeline.ollama_client.post.call_count == 1
    
    @pytest.mark.asyncio
    async def test_store_chunks(self, pipeline):
        """Test storing chunks in database."""
        mock_conn = AsyncMock()
        mock_conn.execute = AsyncMock()
        pipeline.db_pool.acquire = AsyncMock()
        pipeline.db_pool.acquire().__aenter__ = AsyncMock(return_value=mock_conn)
        pipeline.db_pool.acquire().__aexit__ = AsyncMock(return_value=None)
        
        chunks = [
            DocumentChunk(
                id="chunk-1",
                document_id="doc-1",
                content="Test content 1",
                page_number=1,
                metadata={},
                embedding=[0.1] * 1536,
            ),
            DocumentChunk(
                id="chunk-2",
                document_id="doc-1",
                content="Test content 2",
                page_number=1,
                metadata={},
                embedding=[0.2] * 1536,
            ),
        ]
        
        stored = await pipeline.store_chunks(chunks)
        
        assert stored == 2
        assert mock_conn.execute.call_count == 2
    
    @pytest.mark.asyncio
    async def test_retrieve_chunks(self, pipeline):
        """Test retrieving chunks from database."""
        mock_conn = AsyncMock()
        mock_conn.fetch = AsyncMock(return_value=[
            {"id": "chunk-1", "content": "Content 1", "page_number": 1, "metadata": {}, "similarity": 0.9},
            {"id": "chunk-2", "content": "Content 2", "page_number": 2, "metadata": {}, "similarity": 0.8},
        ])
        pipeline.db_pool.acquire = AsyncMock()
        pipeline.db_pool.acquire().__aenter__ = AsyncMock(return_value=mock_conn)
        pipeline.db_pool.acquire().__aexit__ = AsyncMock(return_value=None)
        
        # Mock embedding generation
        pipeline.generate_embeddings = AsyncMock(return_value=[[0.1] * 1536])
        
        results = await pipeline.retrieve("doc-1", "test query", top_k=5, threshold=0.7)
        
        assert len(results) == 2
        assert all(isinstance(r, RetrievedChunk) for r in results)
        assert results[0].similarity > results[1].similarity  # Sorted by similarity


class TestDocumentChunk:
    """Tests for DocumentChunk dataclass."""
    
    def test_document_chunk_creation(self):
        chunk = DocumentChunk(
            id="test-id",
            document_id="doc-1",
            content="Test content",
            page_number=1,
            metadata={"source": "pdf"},
            embedding=[0.1] * 1536,
        )
        
        assert chunk.id == "test-id"
        assert chunk.document_id == "doc-1"
        assert chunk.page_number == 1
        assert chunk.embedding is not None
        assert len(chunk.embedding) == 1536


class TestRetrievedChunk:
    """Tests for RetrievedChunk dataclass."""
    
    def test_retrieved_chunk_creation(self):
        chunk = RetrievedChunk(
            chunk_id="test-id",
            content="Test content",
            page_number=1,
            similarity=0.95,
            metadata={"source": "pdf"},
        )
        
        assert chunk.chunk_id == "test-id"
        assert chunk.similarity == 0.95
        assert chunk.page_number == 1


if __name__ == "__main__":
    pytest.main([__file__, "-v"])