import logging
import structlog
from prometheus_client import Counter, Histogram


def configure_logging(log_level: str = "info") -> None:
    numeric_level = getattr(logging, log_level.upper(), logging.INFO)
    structlog.configure(
        processors=[
            structlog.contextvars.merge_contextvars,
            structlog.processors.add_log_level,
            structlog.processors.TimeStamper(fmt="iso"),
            structlog.processors.JSONRenderer(),
        ],
        wrapper_class=structlog.make_filtering_bound_logger(numeric_level),
        context_class=dict,
        logger_factory=structlog.PrintLoggerFactory(),
        cache_logger_on_first_use=True,
    )


logger = structlog.get_logger("docuflow.ai_worker")

RAG_INGESTION_COUNTER = Counter(
    "docuflow_rag_ingestions_total",
    "Total de documents ingérés dans pgvector",
    ["status", "privacy_mode"],
)

AGENT_EXECUTION_HISTOGRAM = Histogram(
    "docuflow_agent_execution_seconds",
    "Temps d'exécution du graphe d'agents LangGraph",
    buckets=[0.5, 1.0, 2.5, 5.0, 10.0, 30.0],
)
