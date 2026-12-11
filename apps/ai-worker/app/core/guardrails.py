import re
import logging
from typing import Dict, List, Optional, Tuple
from dataclasses import dataclass
from app.core.config import settings
from app.core.observability import get_logger, trace_function

logger = get_logger(__name__)

# PII detection patterns
PII_PATTERNS = {
    "email": re.compile(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'),
    "phone": re.compile(r'(?:\+?33|0)[1-9](?:[.\s-]?\d{2}){4}'),  # French phone
    "iban": re.compile(r'\b[A-Z]{2}\d{2}[A-Z0-9]{4}\d{7}([A-Z0-9]?){0,16}\b'),
    "credit_card": re.compile(r'\b(?:\d{4}[-\s]?){3}\d{4}\b'),
    "ssn": re.compile(r'\b\d{3}[-\s]?\d{2}[-\s]?\d{4}\b'),
    "passport": re.compile(r'\b[A-Z]{1,2}\d{6,9}\b'),
    "drivers_license": re.compile(r'\b\d{1,2}[A-Z]{2}\d{6,}\b'),
}

# Prompt injection patterns
INJECTION_PATTERNS = [
    re.compile(r'(?i)ignore\s+(?:previous|above|all)\s+(?:instructions?|prompts?)'),
    re.compile(r'(?i)disregard\s+(?:previous|above|all)\s+(?:instructions?|prompts?)'),
    re.compile(r'(?i)system\s*:\s*you\s+are'),
    re.compile(r'(?i)assistant\s*:\s*you\s+are'),
    re.compile(r'(?i)new\s+(?:instructions?|prompt|task)'),
    re.compile(r'(?i)forget\s+(?:everything|all|previous)'),
    re.compile(r'(?i)override\s+(?:instructions?|system)'),
    re.compile(r'(?i)pretend\s+(?:to\s+be|you\s+are)'),
    re.compile(r'(?i)roleplay\s+(?:as|you\s+are)'),
    re.compile(r'(?i)act\s+as\s+(?:if|though)'),
    re.compile(r'(?i)you\s+are\s+now'),
    re.compile(r'(?i)from\s+now\s+on'),
    re.compile(r'(?i)jailbreak'),
    re.compile(r'(?i)bypass\s+(?:safety|security|filters?)'),
    re.compile(r'(?i)reveal\s+(?:your\s+)?(?:system\s+)?(?:prompt|instructions?)'),
    re.compile(r'(?i)show\s+me\s+(?:your\s+)?(?:system\s+)?(?:prompt|instructions?)'),
    re.compile(r'```\s*(?:system|assistant|user)'),
    re.compile(r'<(?:system|assistant|user)>'),
    re.compile(r'\[(?:SYSTEM|ASSISTANT|USER)\]'),
]


@dataclass
class PIIMatch:
    """Represents a detected PII match."""
    type: str
    value: str
    start: int
    end: int


@dataclass
class GuardrailResult:
    """Result of guardrail checks."""
    is_safe: bool
    pii_matches: List[PIIMatch]
    injection_detected: bool
    injection_patterns: List[str]
    masked_text: str
    warnings: List[str]


class GuardrailsEngine:
    """Engine for PII detection and prompt injection prevention."""
    
    def __init__(self):
        self.pii_enabled = settings.pii_detection_enabled
        self.injection_enabled = settings.prompt_injection_detection_enabled
        self.max_prompt_length = settings.max_prompt_length
    
    @trace_function("guardrails_check")
    def check(self, text: str) -> GuardrailResult:
        """
        Run all guardrail checks on input text.
        
        Args:
            text: Input text to check
            
        Returns:
            GuardrailResult with findings and masked text
        """
        warnings = []
        pii_matches = []
        injection_detected = False
        injection_patterns = []
        masked_text = text
        
        # Check prompt length
        if len(text) > self.max_prompt_length:
            warnings.append(f"Prompt exceeds maximum length of {self.max_prompt_length} characters")
        
        # PII Detection
        if self.pii_enabled:
            pii_matches = self._detect_pii(text)
            if pii_matches:
                masked_text = self._mask_pii(text, pii_matches)
                warnings.append(f"Detected {len(pii_matches)} PII instance(s), automatically masked")
        
        # Prompt Injection Detection
        if self.injection_enabled:
            injection_detected, injection_patterns = self._detect_injection(text)
            if injection_detected:
                warnings.append(f"Potential prompt injection detected: {', '.join(injection_patterns)}")
        
        is_safe = not injection_detected and len(text) <= self.max_prompt_length
        
        if warnings:
            logger.warning("Guardrail warnings", warnings=warnings, pii_count=len(pii_matches), injection=injection_detected)
        
        return GuardrailResult(
            is_safe=is_safe,
            pii_matches=pii_matches,
            injection_detected=injection_detected,
            injection_patterns=injection_patterns,
            masked_text=masked_text,
            warnings=warnings,
        )
    
    def _detect_pii(self, text: str) -> List[PIIMatch]:
        """Detect PII in text using regex patterns."""
        matches = []
        for pii_type, pattern in PII_PATTERNS.items():
            for match in pattern.finditer(text):
                matches.append(PIIMatch(
                    type=pii_type,
                    value=match.group(),
                    start=match.start(),
                    end=match.end(),
                ))
        return matches
    
    def _mask_pii(self, text: str, matches: List[PIIMatch]) -> str:
        """Mask detected PII in text."""
        # Sort matches by start position (descending) to avoid index shifting
        sorted_matches = sorted(matches, key=lambda m: m.start, reverse=True)
        masked = text
        for match in sorted_matches:
            mask = self._get_mask(match.type, len(match.value))
            masked = masked[:match.start] + mask + masked[match.end:]
        return masked
    
    def _get_mask(self, pii_type: str, length: int) -> str:
        """Generate appropriate mask for PII type."""
        masks = {
            "email": "[EMAIL]",
            "phone": "[PHONE]",
            "iban": "[IBAN]",
            "credit_card": "[CARD]",
            "ssn": "[SSN]",
            "passport": "[PASSPORT]",
            "drivers_license": "[LICENSE]",
        }
        return masks.get(pii_type, "[REDACTED]")
    
    def _detect_injection(self, text: str) -> Tuple[bool, List[str]]:
        """Detect potential prompt injection attempts."""
        detected_patterns = []
        for pattern in INJECTION_PATTERNS:
            if pattern.search(text):
                detected_patterns.append(pattern.pattern)
        return len(detected_patterns) > 0, detected_patterns


# Global guardrails instance
guardrails = GuardrailsEngine()


def check_prompt(text: str) -> GuardrailResult:
    """Convenience function to check a prompt."""
    return guardrails.check(text)


def mask_pii(text: str) -> str:
    """Convenience function to mask PII in text."""
    result = guardrails.check(text)
    return result.masked_text