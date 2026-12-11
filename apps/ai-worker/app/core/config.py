import os
from functools import lru_cache
from typing import Optional
from pydantic_settings import BaseSettings
from pydantic import Field


class Settings(BaseSettings):
    """Configuration settings for the AI Worker."""
    
    # Application
    app_name: str = "DocuFlow AI Worker"
    app_version: str = "1.0.0"
    debug: bool = Field(default=False, alias="DEBUG")
    log_level: str = Field(default="INFO", alias="LOG_LEVEL")
    
    # Database
    database_url: str = Field(
        default="postgresql://docuflow:supersecret@localhost:5432/docuflow_db",
        alias="DATABASE_URL"
    )
    
    # Redis
    redis_url: str = Field(default="redis://localhost:6379", alias="REDIS_URL")
    
    # AI Providers
    openai_api_key: Optional[str] = Field(default=None, alias="OPENAI_API_KEY")
    openrouter_api_key: Optional[str] = Field(default=None, alias="OPENROUTER_API_KEY")
    openrouter_base_url: str = Field(default="https://openrouter.ai/api/v1", alias="OPENROUTER_BASE_URL")
    openrouter_model: str = Field(default="nvidia/nemotron-3-ultra", alias="OPENROUTER_MODEL")
    ollama_base_url: str = Field(default="http://localhost:11434", alias="OLLAMA_BASE_URL")
    ollama_model: str = Field(default="llama3.1:8b", alias="OLLAMA_MODEL")
    default_llm_provider: str = Field(default="openrouter", alias="DEFAULT_LLM_PROVIDER")
    
    # Embeddings
    embedding_model: str = Field(default="text-embedding-3-small", alias="EMBEDDING_MODEL")
    embedding_dimension: int = Field(default=1536, alias="EMBEDDING_DIMENSION")
    embedding_batch_size: int = Field(default=100, alias="EMBEDDING_BATCH_SIZE")
    
    # RAG Pipeline
    chunk_size: int = Field(default=1000, alias="CHUNK_SIZE")
    chunk_overlap: int = Field(default=200, alias="CHUNK_OVERLAP")
    top_k: int = Field(default=5, alias="TOP_K")
    similarity_threshold: float = Field(default=0.7, alias="SIMILARITY_THRESHOLD")
    
    # Guardrails
    pii_detection_enabled: bool = Field(default=True, alias="PII_DETECTION_ENABLED")
    prompt_injection_detection_enabled: bool = Field(default=True, alias="PROMPT_INJECTION_DETECTION_ENABLED")
    max_prompt_length: int = Field(default=10000, alias="MAX_PROMPT_LENGTH")
    
    # Evaluation
    ragas_enabled: bool = Field(default=True, alias="RAGAS_ENABLED")
    faithfulness_threshold: float = Field(default=0.85, alias="FAITHFULNESS_THRESHOLD")
    answer_relevancy_threshold: float = Field(default=0.80, alias="ANSWER_RELEVANCY_THRESHOLD")
    
    # Timeouts
    llm_timeout: int = Field(default=120, alias="LLM_TIMEOUT")
    embedding_timeout: int = Field(default=60, alias="EMBEDDING_TIMEOUT")
    
    class Config:
        env_file = ".env"
        env_file_encoding = "utf-8"
        case_sensitive = False
        extra = "ignore"


@lru_cache()
def get_settings() -> Settings:
    """Get cached settings instance."""
    return Settings()


settings = get_settings()