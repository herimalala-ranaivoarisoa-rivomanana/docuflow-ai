#!/usr/bin/env python3
"""
Ragas Evaluation Script for DocuFlow AI
Runs automated quality checks on the RAG pipeline using Ragas metrics.
"""

import asyncio
import json
import os
import sys
from pathlib import Path
from typing import List, Dict, Any

# Add app to path
sys.path.insert(0, str(Path(__file__).parent.parent))

from ragas import evaluate
from ragas.metrics import (
    faithfulness,
    answer_relevancy,
    context_precision,
    context_recall,
)
from datasets import Dataset
from langchain_openai import ChatOpenAI, OpenAIEmbeddings

from app.core.config import settings
from app.rag.pipeline import RAGPipeline
from app.agents.audit_graph import AuditGraph, get_audit_graph


async def load_test_dataset() -> List[Dict[str, Any]]:
    """Load test dataset from JSON file."""
    dataset_path = Path(__file__).parent / "dataset.json"
    if dataset_path.exists():
        with open(dataset_path, "r") as f:
            return json.load(f)
    return []


async def run_evaluation():
    """Run Ragas evaluation on the RAG pipeline."""
    print("🔍 Starting Ragas evaluation...")
    
    # Initialize pipeline
    rag_pipeline = RAGPipeline()
    await rag_pipeline.initialize_db()
    
    llm_agent = LLMAgent(rag_pipeline)
    audit_graph = get_audit_graph(rag_pipeline, llm_agent)
    
    # Load test cases
    test_cases = await load_test_dataset()
    if not test_cases:
        print("⚠️  No test dataset found, using default test cases")
        test_cases = [
            {
                "document_id": "test-doc-1",
                "question": "Extract the total amount and currency from this invoice",
                "ground_truth": "The total amount is 1500 EUR",
                "contexts": ["Invoice total: 1500 EUR", "Payment due: 30 days"],
            },
            {
                "document_id": "test-doc-2",
                "question": "What are the payment terms and any penalties?",
                "ground_truth": "Payment terms are 30 days with 2% late penalty",
                "contexts": ["Payment terms: 30 days", "Late penalty: 2% per month"],
            },
        ]
    
    # Initialize LLM for evaluation (use OpenRouter if available, fallback to OpenAI)
    if settings.openrouter_api_key:
        eval_llm = ChatOpenAI(
            model=settings.openrouter_model,
            temperature=0,
            api_key=settings.openrouter_api_key,
            base_url=settings.openrouter_base_url,
        )
        eval_embeddings = OpenAIEmbeddings(
            model="text-embedding-3-small",
            api_key=settings.openrouter_api_key,
            base_url=settings.openrouter_base_url,
        )
    else:
        eval_llm = ChatOpenAI(
            model="gpt-4o-mini",
            temperature=0,
            api_key=settings.openai_api_key,
        )
        eval_embeddings = OpenAIEmbeddings(
            model="text-embedding-3-small",
            api_key=settings.openai_api_key,
        )
    
    # Run evaluations
    results = {
        "faithfulness": [],
        "answer_relevancy": [],
        "context_precision": [],
        "context_recall": [],
    }
    
    for i, test_case in enumerate(test_cases):
        print(f"\n📝 Evaluating test case {i+1}/{len(test_cases)}")
        
        # Run audit
        events = []
        async for event in audit_graph.execute(
            document_id=test_case["document_id"],
            prompt=test_case["question"],
            privacy_mode=False,
            trace_id=f"eval-{i}",
        ):
            events.append(event)
        
        # Extract answer and contexts
        answer = ""
        contexts = []
        
        for event in events:
            if event.get("step") == "synthesize_audit" and "summary" in event.get("data", {}):
                answer = event["data"]["summary"]
            elif event.get("step") == "retrieve" and "retrieved_chunks" in event.get("data", {}):
                contexts = [c["content"] for c in event["data"]["retrieved_chunks"]]
        
        if not answer:
            print(f"⚠️  No answer generated for test case {i+1}")
            continue
        
        # Prepare dataset for Ragas
        eval_data = {
            "question": [test_case["question"]],
            "answer": [answer],
            "contexts": [contexts],
            "ground_truth": [test_case["ground_truth"]],
        }
        
        dataset = Dataset.from_dict(eval_data)
        
        # Run metrics
        try:
            eval_result = evaluate(
                dataset,
                metrics=[
                    faithfulness,
                    answer_relevancy,
                    context_precision,
                    context_recall,
                ],
                llm=eval_llm,
                embeddings=eval_embeddings,
            )
            
            for metric_name in results.keys():
                score = eval_result[metric_name]
                results[metric_name].append(score)
                print(f"  {metric_name}: {score:.4f}")
                
        except Exception as e:
            print(f"  ❌ Evaluation failed: {e}")
    
    # Calculate averages
    print("\n📊 Evaluation Summary:")
    print("=" * 50)
    
    all_passed = True
    for metric_name, scores in results.items():
        if scores:
            avg_score = sum(scores) / len(scores)
            threshold = getattr(settings, f"{metric_name}_threshold", 0.75)
            status = "✅ PASS" if avg_score >= threshold else "❌ FAIL"
            if avg_score < threshold:
                all_passed = False
            print(f"  {metric_name}: {avg_score:.4f} (threshold: {threshold}) {status}")
        else:
            print(f"  {metric_name}: No data")
    
    print("=" * 50)
    
    # Save results
    output_path = Path(__file__).parent / "evaluation_results.json"
    with open(output_path, "w") as f:
        json.dump({
            "results": results,
            "averages": {k: sum(v)/len(v) if v else 0 for k, v in results.items()},
            "passed": all_passed,
            "test_cases_count": len(test_cases),
        }, f, indent=2)
    
    print(f"\n💾 Results saved to {output_path}")
    
    await rag_pipeline.close()
    
    return all_passed


if __name__ == "__main__":
    if not settings.openai_api_key:
        print("❌ OPENAI_API_KEY not set. Skipping evaluation.")
        sys.exit(0)
    
    passed = asyncio.run(run_evaluation())
    sys.exit(0 if passed else 1)