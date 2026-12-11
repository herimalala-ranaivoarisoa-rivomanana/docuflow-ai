import asyncio
import uuid
import logging
from typing import Dict, Any, List, AsyncGenerator, Optional
from dataclasses import dataclass, field
from datetime import datetime
from enum import Enum

from langgraph.graph import StateGraph, END
from langgraph.checkpoint.memory import MemorySaver

from app.rag.pipeline import RAGPipeline, RetrievedChunk, LLMAgent
from app.core.guardrails import check_prompt
from app.core.observability import get_logger, trace_function

logger = get_logger(__name__)


class AuditStep(str, Enum):
    """Audit workflow steps."""
    RETRIEVE = "retrieve"
    EXTRACT_STRUCTURED = "extract_structured"
    SYNTHESIZE_AUDIT = "synthesize_audit"
    COMPLETED = "completed"
    ERROR = "error"


@dataclass
class AuditState:
    """State for the audit workflow."""
    document_id: str
    prompt: str
    privacy_mode: bool
    trace_id: str
    
    # Step outputs
    retrieved_chunks: List[RetrievedChunk] = field(default_factory=list)
    structured_data: Dict[str, Any] = field(default_factory=dict)
    summary: str = ""
    
    # Workflow control
    current_step: AuditStep = AuditStep.RETRIEVE
    error: Optional[str] = None
    completed: bool = False


class AuditGraph:
    """LangGraph-based audit workflow orchestrator."""
    
    def __init__(self, rag_pipeline: RAGPipeline, llm_agent: LLMAgent):
        self.rag_pipeline = rag_pipeline
        self.llm_agent = llm_agent
        self.graph = self._build_graph()
        self.checkpointer = MemorySaver()
    
    def _build_graph(self) -> StateGraph:
        """Build the LangGraph workflow."""
        workflow = StateGraph(AuditState)
        
        # Add nodes
        workflow.add_node("retrieve", self._retrieve_node)
        workflow.add_node("extract_structured", self._extract_structured_node)
        workflow.add_node("synthesize_audit", self._synthesize_audit_node)
        
        # Add edges
        workflow.set_entry_point("retrieve")
        workflow.add_edge("retrieve", "extract_structured")
        workflow.add_edge("extract_structured", "synthesize_audit")
        workflow.add_edge("synthesize_audit", END)
        
        # Add conditional edges for error handling
        workflow.add_conditional_edges(
            "retrieve",
            self._check_error,
            {AuditStep.ERROR: END, AuditStep.EXTRACT_STRUCTURED: "extract_structured"}
        )
        workflow.add_conditional_edges(
            "extract_structured",
            self._check_error,
            {AuditStep.ERROR: END, AuditStep.SYNTHESIZE_AUDIT: "synthesize_audit"}
        )
        workflow.add_conditional_edges(
            "synthesize_audit",
            self._check_error,
            {AuditStep.ERROR: END, AuditStep.COMPLETED: END}
        )
        
        return workflow.compile(checkpointer=self.checkpointer)
    
    def _check_error(self, state: AuditState) -> str:
        """Check if error occurred and route accordingly."""
        if state.error:
            return AuditStep.ERROR
        return state.current_step
    
    @trace_function("retrieve_node")
    async def _retrieve_node(self, state: AuditState) -> AuditState:
        """Retrieve relevant chunks for the query."""
        logger.info("Starting retrieval", document_id=state.document_id, trace_id=state.trace_id)
        
        try:
            chunks = await self.rag_pipeline.retrieve(
                state.document_id,
                state.prompt,
            )
            state.retrieved_chunks = chunks
            state.current_step = AuditStep.EXTRACT_STRUCTURED
            logger.info("Retrieval complete", count=len(chunks), trace_id=state.trace_id)
        except Exception as e:
            logger.error("Retrieval failed", error=str(e), trace_id=state.trace_id)
            state.error = f"Retrieval failed: {str(e)}"
            state.current_step = AuditStep.ERROR
        
        return state
    
    @trace_function("extract_structured_node")
    async def _extract_structured_node(self, state: AuditState) -> AuditState:
        """Extract structured data from retrieved chunks."""
        logger.info("Starting structured extraction", trace_id=state.trace_id)
        
        try:
            structured_data = await self.llm_agent.extract_structured(
                state.document_id,
                state.prompt,
                state.retrieved_chunks,
                state.privacy_mode,
            )
            state.structured_data = structured_data
            state.current_step = AuditStep.SYNTHESIZE_AUDIT
            logger.info("Structured extraction complete", trace_id=state.trace_id)
        except Exception as e:
            logger.error("Structured extraction failed", error=str(e), trace_id=state.trace_id)
            state.error = f"Structured extraction failed: {str(e)}"
            state.current_step = AuditStep.ERROR
        
        return state
    
    @trace_function("synthesize_audit_node")
    async def _synthesize_audit_node(self, state: AuditState) -> AuditState:
        """Synthesize final audit report."""
        logger.info("Starting audit synthesis", trace_id=state.trace_id)
        
        try:
            summary = await self.llm_agent.synthesize_audit(
                state.document_id,
                state.prompt,
                state.retrieved_chunks,
                state.structured_data,
                state.privacy_mode,
            )
            state.summary = summary
            state.current_step = AuditStep.COMPLETED
            state.completed = True
            logger.info("Audit synthesis complete", trace_id=state.trace_id)
        except Exception as e:
            logger.error("Audit synthesis failed", error=str(e), trace_id=state.trace_id)
            state.error = f"Audit synthesis failed: {str(e)}"
            state.current_step = AuditStep.ERROR
        
        return state
    
    async def execute(
        self,
        document_id: str,
        prompt: str,
        privacy_mode: bool,
        trace_id: str,
    ) -> AsyncGenerator[Dict[str, Any], None]:
        """
        Execute the audit workflow and yield step events.
        
        Args:
            document_id: Document to audit
            prompt: Audit instruction
            privacy_mode: Use local Ollama
            trace_id: Distributed trace ID
            
        Yields:
            Dict with step events for SSE streaming
        """
        initial_state = AuditState(
            document_id=document_id,
            prompt=prompt,
            privacy_mode=privacy_mode,
            trace_id=trace_id,
        )
        
        config = {"configurable": {"thread_id": trace_id}}
        
        async for event in self.graph.astream(initial_state, config=config):
            for node_name, node_state in event.items():
                step_data = {
                    "step": node_name,
                    "data": {},
                }
                
                if node_name == "retrieve" and node_state.get("retrieved_chunks"):
                    step_data["data"]["retrieved_chunks"] = [
                        {
                            "chunk_id": c.chunk_id,
                            "content": c.content[:200] + "..." if len(c.content) > 200 else c.content,
                            "page_number": c.page_number,
                            "similarity": c.similarity,
                        }
                        for c in node_state["retrieved_chunks"]
                    ]
                
                elif node_name == "extract_structured" and node_state.get("structured_data"):
                    step_data["data"]["structured_data"] = node_state["structured_data"]
                
                elif node_name == "synthesize_audit" and node_state.get("summary"):
                    step_data["data"]["summary"] = node_state["summary"]
                
                if node_state.get("error"):
                    step_data = {
                        "step": "error",
                        "message": node_state["error"],
                    }
                
                yield step_data
        
        # Final completion event
        final_state = await self.graph.aget_state(config)
        if final_state.values and not final_state.values.get("error"):
            yield {"step": "completed", "latency_seconds": 0}


# Global audit graph instance
audit_graph: Optional[AuditGraph] = None


def get_audit_graph(rag_pipeline: RAGPipeline, llm_agent: LLMAgent) -> AuditGraph:
    """Get or create global audit graph instance."""
    global audit_graph
    if audit_graph is None:
        audit_graph = AuditGraph(rag_pipeline, llm_agent)
    return audit_graph