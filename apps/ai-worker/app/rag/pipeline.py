import uuid
import pymupdf as fitz
import psycopg
from pgvector.psycopg import register_vector
from langchain_text_splitters import RecursiveCharacterTextSplitter
from langchain_openai import OpenAIEmbeddings
from langchain_ollama import OllamaEmbeddings
from app.core.config import settings
from app.core.guardrails import guardrails
from app.core.observability import logger, RAG_INGESTION_COUNTER


class RAGPipeline:
    def __init__(self) -> None:
        self.splitter = RecursiveCharacterTextSplitter(
            chunk_size=1000,
            chunk_overlap=150,
            separators=["\n\n", "\n", ".", " "],
        )

    def _get_embeddings_model(self, privacy_mode: bool):
        if privacy_mode:
            return OllamaEmbeddings(
                model=settings.ollama_model,
                base_url=settings.ollama_base_url,
            )
        return OpenAIEmbeddings(
            model=settings.embedding_model,
            api_key=settings.openai_api_key,
        )

    def ingest_pdf(self, document_id: str, file_path: str, privacy_mode: bool) -> int:
        try:
            doc = fitz.open(file_path)
            embeddings_model = self._get_embeddings_model(privacy_mode)
            chunks_to_insert = []

            for page_index, page in enumerate(doc):
                raw_text = page.get_text("text").strip()
                if not raw_text:
                    continue

                clean_text = (
                    guardrails.sanitize_pii(raw_text) if privacy_mode else raw_text
                )
                split_texts = self.splitter.split_text(clean_text)

                if not split_texts:
                    continue

                vectors = embeddings_model.embed_documents(split_texts)

                for content, vector in zip(split_texts, vectors):
                    chunks_to_insert.append(
                        (
                            str(uuid.uuid4()),
                            document_id,
                            content,
                            page_index + 1,
                            vector,
                        )
                    )

            if not chunks_to_insert:
                logger.warning("document_empty_no_text", document_id=document_id)
                return 0

            with psycopg.connect(settings.database_url) as conn:
                register_vector(conn)
                with conn.cursor() as cur:
                    cur.executemany(
                        """
                        INSERT INTO "DocumentChunk" ("id", "documentId", "content", "pageNumber", "embedding")
                        VALUES (%s, %s, %s, %s, %s)
                        """,
                        chunks_to_insert,
                    )
                conn.commit()

            RAG_INGESTION_COUNTER.labels(
                status="success", privacy_mode=str(privacy_mode)
            ).inc()
            logger.info(
                "document_indexed",
                document_id=document_id,
                chunks_count=len(chunks_to_insert),
            )
            return len(chunks_to_insert)

        except Exception as exc:
            RAG_INGESTION_COUNTER.labels(
                status="error", privacy_mode=str(privacy_mode)
            ).inc()
            logger.error(
                "document_ingestion_failed", document_id=document_id, error=str(exc)
            )
            raise

    def retrieve_context(
        self, document_id: str, query: str, privacy_mode: bool, top_k: int = 5
    ) -> list[dict]:
        embeddings_model = self._get_embeddings_model(privacy_mode)
        query_vector = embeddings_model.embed_query(query)

        with psycopg.connect(settings.database_url) as conn:
            register_vector(conn)
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT "id", "content", "pageNumber", 1 - ("embedding" <=> %s::vector) AS similarity
                    FROM "DocumentChunk"
                    WHERE "documentId" = %s
                    ORDER BY "embedding" <=> %s::vector
                    LIMIT %s
                    """,
                    (query_vector, document_id, query_vector, top_k),
                )
                rows = cur.fetchall()

        return [
            {
                "chunk_id": row[0],
                "content": row[1],
                "page_number": row[2],
                "similarity": float(row[3]),
            }
            for row in rows
        ]


rag_pipeline = RAGPipeline()
