import json
import sys
from pathlib import Path
from langchain_openai import ChatOpenAI, OpenAIEmbeddings
from ragas import evaluate, EvaluationDataset, SingleTurnSample
from ragas.metrics import Faithfulness, ResponseRelevancy
from ragas.llms import LangchainLLMWrapper
from ragas.embeddings import LangchainEmbeddingsWrapper
from app.core.config import settings
from app.core.observability import logger

FAITHFULNESS_THRESHOLD = 0.85
RELEVANCY_THRESHOLD = 0.80


def load_evaluation_dataset(dataset_path: Path) -> EvaluationDataset:
    raw_data = json.loads(dataset_path.read_text(encoding="utf-8"))
    samples = []

    llm = ChatOpenAI(
        model=settings.openai_model,
        api_key=settings.openai_api_key,
        temperature=0,
    )

    for item in raw_data:
        context_block = "\n".join(item["retrieved_contexts"])
        prompt = (
            f"Réponds uniquement à partir du contexte suivant.\n"
            f"Contexte:\n{context_block}\n\n"
            f"Question: {item['user_input']}"
        )
        generated_response = str(llm.invoke(prompt).content)

        samples.append(
            SingleTurnSample(
                user_input=item["user_input"],
                response=generated_response,
                retrieved_contexts=item["retrieved_contexts"],
                reference=item["reference"],
            )
        )

    return EvaluationDataset(samples=samples)


def run_ci_evaluation() -> None:
    base_dir = Path(__file__).parent
    dataset_path = base_dir / "dataset.json"
    report_path = base_dir / "latest_eval_report.json"

    evaluator_llm = LangchainLLMWrapper(
        ChatOpenAI(
            model=settings.openai_model,
            api_key=settings.openai_api_key,
            temperature=0,
        )
    )
    evaluator_embeddings = LangchainEmbeddingsWrapper(
        OpenAIEmbeddings(
            model=settings.embedding_model,
            api_key=settings.openai_api_key,
        )
    )

    dataset = load_evaluation_dataset(dataset_path)
    metrics = [
        Faithfulness(llm=evaluator_llm),
        ResponseRelevancy(llm=evaluator_llm, embeddings=evaluator_embeddings),
    ]

    result = evaluate(dataset=dataset, metrics=metrics)
    scores_df = result.to_pandas()

    avg_faithfulness = float(scores_df["faithfulness"].mean())
    avg_relevancy = float(scores_df["answer_relevancy"].mean())

    report = {
        "faithfulness": round(avg_faithfulness, 4),
        "answer_relevancy": round(avg_relevancy, 4),
        "thresholds": {
            "faithfulness": FAITHFULNESS_THRESHOLD,
            "answer_relevancy": RELEVANCY_THRESHOLD,
        },
        "passed": avg_faithfulness >= FAITHFULNESS_THRESHOLD
        and avg_relevancy >= RELEVANCY_THRESHOLD,
    }

    report_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    logger.info("ragas_evaluation_completed", **report)

    if not report["passed"]:
        logger.error("ragas_quality_gate_failed", **report)
        sys.exit(1)


if __name__ == "__main__":
    run_ci_evaluation()
