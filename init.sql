-- DocuFlow AI - Database Initialization Script
-- Creates required extensions, tables, and indexes for pgvector

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS uuid-ossp;

-- Create custom enum types
DO $$ BEGIN
    CREATE TYPE doc_status AS ENUM ('PROCESSING', 'INDEXED', 'FAILED');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- Documents table
CREATE TABLE IF NOT EXISTS documents (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    filename VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    status doc_status NOT NULL DEFAULT 'PROCESSING',
    privacy_mode BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Document chunks table with vector embeddings
CREATE TABLE IF NOT EXISTS document_chunks (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    document_id UUID NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    page_number INTEGER NOT NULL,
    metadata JSONB,
    embedding vector(1536),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Audit runs table
CREATE TABLE IF NOT EXISTS audit_runs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    document_id UUID NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
    prompt TEXT NOT NULL,
    structured_data JSONB,
    summary TEXT,
    webhook_sent BOOLEAN NOT NULL DEFAULT false,
    trace_id VARCHAR(100),
    latency_ms INTEGER,
    token_cost NUMERIC(10, 6),
    faithfulness NUMERIC(5, 4),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_documents_status ON documents(status);
CREATE INDEX IF NOT EXISTS idx_documents_privacy_mode ON documents(privacy_mode);
CREATE INDEX IF NOT EXISTS idx_documents_created_at ON documents(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_document_chunks_document_id ON document_chunks(document_id);
CREATE INDEX IF NOT EXISTS idx_document_chunks_page_number ON document_chunks(page_number);
CREATE INDEX IF NOT EXISTS idx_audit_runs_document_id ON audit_runs(document_id);
CREATE INDEX IF NOT EXISTS idx_audit_runs_created_at ON audit_runs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_runs_trace_id ON audit_runs(trace_id);

-- Vector similarity search index (HNSW)
CREATE INDEX IF NOT EXISTS idx_document_chunks_embedding_hnsw 
    ON document_chunks 
    USING hnsw (embedding vector_cosine_ops)
    WITH (m = 16, ef_construction = 64);

-- Full-text search index on document chunks
CREATE INDEX IF NOT EXISTS idx_document_chunks_content_fts 
    ON document_chunks 
    USING gin (to_tsvector('french', content));

-- Partial index for privacy mode documents
CREATE INDEX IF NOT EXISTS idx_documents_privacy_processing 
    ON documents(created_at DESC) 
    WHERE privacy_mode = true AND status = 'PROCESSING';

-- Function to update updated_at timestamp (if needed)
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Grant permissions (adjust as needed for production)
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO docuflow;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO docuflow;