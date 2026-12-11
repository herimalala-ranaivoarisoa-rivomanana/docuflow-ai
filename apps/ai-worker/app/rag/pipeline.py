import asyncio
import logging
import uuid
from typing import List, Dict, Any, Optional, AsyncGenerator
from dataclasses import dataclass
from datetime import datetime

import fitz  # PyMuPDF
from openai import AsyncOpenAI
import httpx
from pgvector.asyncpg import register_vector
import asyncpg

from app.core.config import settings
from app.core.guardrails import check_prompt, GuardrailResult
from app.core.observability import get_logger, metrics, trace_function

logger = get_logger(__name__)


@dataclass
class DocumentChunk:
    """Represents a document chunk with embedding."""
    id: str
    document_id: str
    content: str
    page_number: int
    metadata: Dict[str, Any]
    embedding: Optional[List[float]] = None


@dataclass
class RetrievedChunk:
    """Represents a retrieved chunk with similarity score."""
    chunk_id: str
    content: str
    page_number: int
    similarity: float
    metadata: Dict[str, Any]


class RAGPipeline:
    """Hybrid RAG pipeline with pgvector and PyMuPDF."""
    
    def __init__(self):
        self.openai_client: Optional[AsyncOpenAI] = None
        self.openrouter_client: Optional[AsyncOpenAI] = None
        self.ollama_client: Optional[httpx.AsyncClient] = None
        self.db_pool: Optional[asyncpg.Pool] = None
        self._initialize_clients()
    
    def _initialize_clients(self):
        """Initialize AI provider clients."""
        if settings.openai_api_key:
            self.openai_client = AsyncOpenAI(
                api_key=settings.openai_api_key,
                timeout=settings.embedding_timeout,
            )
        
        if settings.openrouter_api_key:
            self.openrouter_client = AsyncOpenAI(
                api_key=settings.openrouter_api_key,
                base_url=settings.openrouter_base_url,
                timeout=settings.embedding_timeout,
            )
        
        self.ollama_client = httpx.AsyncClient(
            base_url=settings.ollama_base_url,
            timeout=settings.embedding_timeout,
        )
    
    async def initialize_db(self):
        """Initialize database connection pool."""
        self.db_pool = await asyncpg.create_pool(
            settings.database_url,
            min_size=2,
            max_size=10,
            init=self._init_connection,
        )
        logger.info("Database pool initialized")
    
    async def _init_connection(self, conn: asyncpg.Connection):
        """Initialize connection with pgvector support."""
        await register_vector(conn)
    
    async def close(self):
        """Close all connections."""
        if self.db_pool:
            await self.db_pool.close()
        if self.ollama_client:
            await self.ollama_client.aclose()
        logger.info("Connections closed")
    
    @trace_function("extract_pdf")
    async def extract_pdf_content(self, file_path: str) -> List[Dict[str, Any]]:
        """
        Extract text content from PDF with page-level metadata.
        
        Args:
            file_path: Path to PDF file
            
        Returns:
            List of dicts with page_number, content, and metadata
        """
        doc = fitz.open(file_path)
        pages = []
        
        for page_num in range(len(doc)):
            page = doc[page_num]
            text = page.get_text("text")
            
            if text.strip():
                pages.append({
                    "page_number": page_num + 1,
                    "content": text.strip(),
                    "metadata": {
                        "page_width": page.rect.width,
                        "page_height": page.rect.height,
                        "char_count": len(text),
                    }
                })
        
        doc.close()
        logger.info("PDF extracted", file_path=file_path, pages=len(pages))
        return pages
    
    @trace_function("chunk_text")
    def chunk_text(self, pages: List[Dict[str, Any]], document_id: str) -> List[DocumentChunk]:
        """
        Split text into overlapping chunks with page metadata.
        
        Args:
            pages: List of page content dicts
            document_id: Parent document ID
            
        Returns:
            List of DocumentChunk objects
        """
        chunks = []
        chunk_size = settings.chunk_size
        overlap = settings.chunk_overlap
        
        for page in pages:
            content = page["content"]
            page_num = page["page_number"]
            metadata = page["metadata"]
            
            # Simple chunking by character count with overlap
            start = 0
            while start < len(content):
                end = min(start + chunk_size, len(content))
                chunk_content = content[start:end]
                
                if chunk_content.strip():
                    chunks.append(DocumentChunk(
                        id=str(uuid.uuid4()),
                        document_id=document_id,
                        content=chunk_content.strip(),
                        page_number=page_num,
                        metadata={
                            **metadata,
                            "chunk_start": start,
                            "chunk_end": end,
                        }
                    ))
                
                start += chunk_size - overlap
        
        logger.info("Text chunked", document_id=document_id, chunks=len(chunks))
        return chunks
    
    @trace_function("generate_embeddings")
    async def generate_embeddings(self, texts: List[str]) -> List[List[float]]:
        """
        Generate embeddings for texts using configured provider.
        
        Args:
            texts: List of texts to embed
            
        Returns:
            List of embedding vectors
        """
        if settings.default_llm_provider == "openai" and self.openai_client:
            return await self._generate_openai_embeddings(texts)
        else:
            return await self._generate_ollama_embeddings(texts)
    
    async def _generate_openai_embeddings(self, texts: List[str]) -> List[List[float]]:
        """Generate embeddings using OpenAI API."""
        response = await self.openai_client.embeddings.create(
            model=settings.embedding_model,
            input=texts,
        )
        return [item.embedding for item in response.data]
    
    async def _generate_ollama_embeddings(self, texts: List[str]) -> List[List[float]]:
        """Generate embeddings using Ollama."""
        embeddings = []
        for text in texts:
            response = await self.ollama_client.post(
                "/api/embeddings",
                json={"model": "nomic-embed-text", "prompt": text},
            )
            response.raise_for_status()
            data = response.json()
            embeddings.append(data["embedding"])
        return embeddings
    
    @trace_function("store_chunks")
    async def store_chunks(self, chunks: List[DocumentChunk]) -> int:
        """
        Store chunks with embeddings in pgvector.
        
        Args:
            chunks: List of DocumentChunk with embeddings
            
        Returns:
            Number of chunks stored
        """
        if not self.db_pool:
            await self.initialize_db()
        
        stored = 0
        async with self.db_pool.acquire() as conn:
            for chunk in chunks:
                if chunk.embedding:
                    await conn.execute(
                        """
                        INSERT INTO document_chunks (id, document_id, content, page_number, metadata, embedding)
                        VALUES ($1, $2, $3, $4, $5, $6)
                        ON CONFLICT (id) DO UPDATE SET
                            content = EXCLUDED.content,
                            page_number = EXCLUDED.page_number,
                            metadata = EXCLUDED.metadata,
                            embedding = EXCLUDED.embedding
                        """,
                        chunk.id,
                        chunk.document_id,
                        chunk.content,
                        chunk.page_number,
                        chunk.metadata,
                        chunk.embedding,
                    )
                    stored += 1
        
        logger.info("Chunks stored", count=stored)
        return stored
    
    @trace_function("retrieve")
    async def retrieve(
        self,
        document_id: str,
        query: str,
        top_k: int = None,
        threshold: float = None,
    ) -> List[RetrievedChunk]:
        """
        Retrieve relevant chunks for a query using vector similarity.
        
        Args:
            document_id: Document to search in
            query: Search query
            top_k: Number of results to return
            threshold: Minimum similarity threshold
            
        Returns:
            List of RetrievedChunk sorted by similarity
        """
        if not self.db_pool:
            await self.initialize_db()
        
        top_k = top_k or settings.top_k
        threshold = threshold or settings.similarity_threshold
        
        # Generate query embedding
        query_embeddings = await self.generate_embeddings([query])
        query_embedding = query_embeddings[0]
        
        async with self.db_pool.acquire() as conn:
            rows = await conn.fetch(
                """
                SELECT id, content, page_number, metadata,
                       1 - (embedding <=> $1) as similarity
                FROM document_chunks
                WHERE document_id = $2
                  AND 1 - (embedding <=> $1) >= $3
                ORDER BY similarity DESC
                LIMIT $4
                """,
                query_embedding,
                document_id,
                threshold,
                top_k,
            )
        
        results = [
            RetrievedChunk(
                chunk_id=row["id"],
                content=row["content"],
                page_number=row["page_number"],
                similarity=float(row["similarity"]),
                metadata=row["metadata"] or {},
            )
            for row in rows
        ]
        
        logger.info("Chunks retrieved", document_id=document_id, count=len(results))
        return results
    
    @trace_function("ingest_document")
    async def ingest_document(self, document_id: str, file_path: str, privacy_mode: bool) -> int:
        """
        Full ingestion pipeline: extract -> chunk -> embed -> store.
        
        Args:
            document_id: Document ID
            file_path: Path to PDF file
            privacy_mode: Use local Ollama if True
            
        Returns:
            Number of chunks indexed
        """
        # Extract PDF content
        pages = await self.extract_pdf_content(file_path)
        
        # Chunk text
        chunks = self.chunk_text(pages, document_id)
        
        # Generate embeddings
        texts = [chunk.content for chunk in chunks]
        embeddings = await self.generate_embeddings(texts)
        
        # Attach embeddings to chunks
        for chunk, embedding in zip(chunks, embeddings):
            chunk.embedding = embedding
        
        # Store in database
        stored = await self.store_chunks(chunks)
        
        return stored


class LLMAgent:
    """LLM agent for structured extraction and audit synthesis."""
    
    def __init__(self, pipeline: RAGPipeline):
        self.pipeline = pipeline
        self.openrouter_client: Optional[AsyncOpenAI] = None
        self.openai_client: Optional[AsyncOpenAI] = None
        self.ollama_client: Optional[httpx.AsyncClient] = None
        self._initialize_llm_clients()
    
    def _initialize_llm_clients(self):
        """Initialize LLM clients - OpenRouter primary, OpenAI fallback, Ollama local."""
        if settings.openrouter_api_key:
            self.openrouter_client = AsyncOpenAI(
                api_key=settings.openrouter_api_key,
                base_url=settings.openrouter_base_url,
                timeout=settings.llm_timeout,
            )
        
        if settings.openai_api_key:
            self.openai_client = AsyncOpenAI(
                api_key=settings.openai_api_key,
                timeout=settings.llm_timeout,
            )
        
        self.ollama_client = httpx.AsyncClient(
            base_url=settings.ollama_base_url,
            timeout=settings.llm_timeout,
        )
    
    @trace_function("llm_extract")
    async def extract_structured(
        self,
        document_id: str,
        prompt: str,
        chunks: List[RetrievedChunk],
        privacy_mode: bool,
    ) -> Dict[str, Any]:
        """
        Extract structured data from retrieved chunks.
        
        Args:
            document_id: Document ID
            prompt: Extraction instruction
            chunks: Retrieved chunks
            privacy_mode: Use local Ollama
            
        Returns:
            Structured data dict
        """
        # Prepare context from chunks
        context = "\n\n".join([
            f"[Page {c.page_number}] {c.content}"
            for c in chunks
        ])
        
        system_prompt = """You are a precise document analysis AI. Extract structured data from the provided document chunks.
Return ONLY valid JSON matching this exact schema:
{
  "total_amount": number or null,
  "currency": string or null,
  "anomalies_detected": string[],
  "requires_human_review": boolean
}"""
        
        user_prompt = f"""Document chunks:
{context}

Instruction: {prompt}

Extract the requested information as JSON."""
        
        # Check guardrails
        guardrail_result = check_prompt(user_prompt)
        if not guardrail_result.is_safe:
            logger.warning("Guardrail blocked extraction", warnings=guardrail_result.warnings)
        
        response = await self._call_llm(
            system_prompt,
            guardrail_result.masked_text,
            privacy_mode,
        )
        
        try:
            import json
            return json.loads(response)
        except json.JSONDecodeError:
            logger.error("Failed to parse LLM JSON response", response=response)
            return {
                "total_amount": None,
                "currency": None,
                "anomalies_detected": ["Failed to parse structured output"],
                "requires_human_review": True,
            }
    
    @trace_function("llm_synthesize")
    async def synthesize_audit(
        self,
        document_id: str,
        prompt: str,
        chunks: List[RetrievedChunk],
        structured_data: Dict[str, Any],
        privacy_mode: bool,
    ) -> str:
        """
        Synthesize audit report from structured data and chunks.
        
        Args:
            document_id: Document ID
            prompt: Original audit prompt
            chunks: Retrieved chunks
            structured_data: Extracted structured data
            privacy_mode: Use local Ollama
            
        Returns:
            Audit summary text
        """
        context = "\n\n".join([
            f"[Page {c.page_number}] {c.content}"
            for c in chunks[:3]  # Limit context for synthesis
        ])
        
        system_prompt = """You are an expert auditor. Synthesize a concise audit report based on the extracted structured data and source documents.
Focus on: key findings, anomalies, risk assessment, and actionable recommendations.
Write in professional business French."""
        
        user_prompt = f"""Document context:
{context}

Structured extraction:
{structured_data}

Original instruction: {prompt}

Write a concise audit report in French."""
        
        guardrail_result = check_prompt(user_prompt)
        response = await self._call_llm(
            system_prompt,
            guardrail_result.masked_text,
            privacy_mode,
        )
        
        return response
    
    async def _call_llm(
        self,
        system_prompt: str,
        user_prompt: str,
        privacy_mode: bool,
    ) -> str:
        """Call LLM with appropriate provider. Priority: OpenRouter > OpenAI > Ollama (privacy)."""
        if privacy_mode:
            return await self._call_ollama(system_prompt, user_prompt)
        
        # Try OpenRouter first (free NVIDIA models)
        if self.openrouter_client:
            return await self._call_openrouter(system_prompt, user_prompt)
        
        # Fallback to OpenAI
        if self.openai_client:
            return await self._call_openai(system_prompt, user_prompt)
        
        # Last resort: Ollama
        return await self._call_ollama(system_prompt, user_prompt)
    
    async def _call_openrouter(self, system_prompt: str, user_prompt: str) -> str:
        """Call OpenRouter API (free NVIDIA models)."""
        response = await self.openrouter_client.chat.completions.create(
            model=settings.openrouter_model,
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            temperature=0.1,
            max_tokens=4096,
            response_format={"type": "json_object"},
        )
        return response.choices[0].message.content
    
    async def _call_openai(self, system_prompt: str, user_prompt: str) -> str:
        """Call OpenAI API."""
        response = await self.openai_client.chat.completions.create(
            model="gpt-4o-mini",
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            temperature=0.1,
            max_tokens=4096,
            response_format={"type": "json_object"},
        )
        return response.choices[0].message.content
    
    async def _call_ollama(self, system_prompt: str, user_prompt: str) -> str:
        """Call Ollama API."""
        response = await self.ollama_client.post(
            "/api/chat",
            json={
                "model": settings.ollama_model,
                "messages": [
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt},
                ],
                "stream": False,
                "format": "json",
            },
        )
        response.raise_for_status()
        data = response.json()
        return data["message"]["content"]


# Global pipeline instance
rag_pipeline = RAGPipeline()
llm_agent = LLMAgent(rag_pipeline)