from typing import TypedDict, List, Optional
from pydantic import BaseModel, Field
from langchain_openai import ChatOpenAI
from langchain_ollama import ChatOllama
from langgraph.graph import StateGraph, END
from app.core.config import settings
from app.rag.pipeline import rag_pipeline


class AuditExtractionSchema(BaseModel):
    total_amount: Optional[float] = Field(
        default=None, description="Montant total identifié dans le document"
    )
    currency: Optional[str] = Field(
        default=None, description="Devise associée au montant"
    )
    anomalies_detected: List[str] = Field(
        default_factory=list, description="Liste des anomalies ou risques détectés"
    )
    requires_human_review: bool = Field(
        default=False, description="Vrai si une validation humaine est requise"
    )


class AgentState(TypedDict):
    document_id: str
    prompt: str
    privacy_mode: bool
    retrieved_chunks: List[dict]
    structured_data: dict
    summary: str


def _get_llm(privacy_mode: bool):
    if privacy_mode:
        return ChatOllama(
            model=settings.ollama_model,
            base_url=settings.ollama_base_url,
            temperature=0,
        )
    return ChatOpenAI(
        model=settings.openai_model,
        api_key=settings.openai_api_key,
        temperature=0,
    )


def retrieve_node(state: AgentState) -> dict:
    chunks = rag_pipeline.retrieve_context(
        document_id=state["document_id"],
        query=state["prompt"],
        privacy_mode=state["privacy_mode"],
    )
    return {"retrieved_chunks": chunks}


def extract_structured_node(state: AgentState) -> dict:
    llm = _get_llm(state["privacy_mode"]).with_structured_output(AuditExtractionSchema)
    context_text = "\n\n".join(
        [f"[Page {c['page_number']}] {c['content']}" for c in state["retrieved_chunks"]]
    )
    instruction = (
        f"Analyse les extraits suivants et extrais les données structurées pour : {state['prompt']}\n\n"
        f"Contexte:\n{context_text}"
    )
    result = llm.invoke(instruction)
    return {"structured_data": result.model_dump()}


def synthesize_audit_node(state: AgentState) -> dict:
    llm = _get_llm(state["privacy_mode"])
    context_text = "\n\n".join(
        [f"[Page {c['page_number']}] {c['content']}" for c in state["retrieved_chunks"]]
    )
    instruction = (
        f"Rédige un rapport d'audit concis basé uniquement sur le contexte fourni. "
        f"Cite systématiquement les numéros de page entre crochets [Page X].\n\n"
        f"Question: {state['prompt']}\n"
        f"Données extraites: {state['structured_data']}\n"
        f"Contexte:\n{context_text}"
    )
    response = llm.invoke(instruction)
    return {"summary": str(response.content)}


workflow = StateGraph(AgentState)
workflow.add_node("retrieve", retrieve_node)
workflow.add_node("extract_structured", extract_structured_node)
workflow.add_node("synthesize_audit", synthesize_audit_node)

workflow.set_entry_point("retrieve")
workflow.add_edge("retrieve", "extract_structured")
workflow.add_edge("extract_structured", "synthesize_audit")
workflow.add_edge("synthesize_audit", END)

audit_agent = workflow.compile()
