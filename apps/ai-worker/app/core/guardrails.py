import re
from presidio_analyzer import AnalyzerEngine
from presidio_anonymizer import AnonymizerEngine


class SecurityGuardrails:
    def __init__(self) -> None:
        self.analyzer = AnalyzerEngine()
        self.anonymizer = AnonymizerEngine()
        self.injection_patterns = [
            r"ignore\s+previous\s+instructions",
            r"system\s+prompt",
            r"bypass\s+security",
        ]

    def sanitize_pii(self, text: str) -> str:
        results = self.analyzer.analyze(
            text=text,
            entities=["EMAIL_ADDRESS", "PHONE_NUMBER", "IBAN_CODE", "CREDIT_CARD"],
            language="en",
        )
        anonymized = self.anonymizer.anonymize(text=text, analyzer_results=results)
        return anonymized.text

    def check_prompt_injection(self, prompt: str) -> bool:
        lowered = prompt.lower()
        return any(re.search(pattern, lowered) for pattern in self.injection_patterns)


guardrails = SecurityGuardrails()
