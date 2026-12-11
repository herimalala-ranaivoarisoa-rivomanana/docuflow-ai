CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- HNSW index for pgvector (requires pgvector 0.5.0+)
-- Run AFTER data ingestion for best build performance
-- CREATE INDEX IF NOT EXISTS "DocumentChunk_embedding_hnsw_idx" 
-- ON "DocumentChunk" USING hnsw (embedding vector_cosine_ops)
-- WITH (m = 16, ef_construction = 64);

-- For immediate use with smaller datasets, use IVFFLAT:
CREATE INDEX IF NOT EXISTS "DocumentChunk_embedding_ivfflat_idx" 
ON "DocumentChunk" USING ivfflat (embedding vector_cosine_ops)
WITH (lists = 100);
