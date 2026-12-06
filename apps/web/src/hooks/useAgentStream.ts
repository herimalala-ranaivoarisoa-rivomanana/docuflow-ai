'use client';

import { useState, useCallback } from 'react';

export interface RetrievedChunk {
  chunk_id: string;
  content: string;
  page_number: number;
  similarity: number;
}

export interface StructuredAuditData {
  total_amount: number | null;
  currency: string | null;
  anomalies_detected: string[];
  requires_human_review: boolean;
}

export interface AgentStreamState {
  isStreaming: boolean;
  currentStep: string | null;
  completedSteps: string[];
  chunks: RetrievedChunk[];
  structuredData: StructuredAuditData | null;
  summary: string;
  latencySeconds: number | null;
  error: string | null;
}

/**
 * Hook React gérant la connexion Server-Sent Events (SSE) vers l'API Gateway
 * pour suivre l'exécution de l'agent IA en temps réel.
 */
export function useAgentStream() {
  const [state, setState] = useState<AgentStreamState>({
    isStreaming: false,
    currentStep: null,
    completedSteps: [],
    chunks: [],
    structuredData: null,
    summary: '',
    latencySeconds: null,
    error: null,
  });

  const startAudit = useCallback((documentId: string, prompt: string) => {
    const apiUrl = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000';
    const encodedPrompt = encodeURIComponent(prompt);
    const url = `${apiUrl}/documents/${documentId}/audit/stream?prompt=${encodedPrompt}`;

    setState({
      isStreaming: true,
      currentStep: 'retrieve',
      completedSteps: [],
      chunks: [],
      structuredData: null,
      summary: '',
      latencySeconds: null,
      error: null,
    });

    const eventSource = new EventSource(url);

    eventSource.onmessage = (event: MessageEvent<string>) => {
      const payload = JSON.parse(event.data) as {
        step: string;
        data?: {
          retrieved_chunks?: RetrievedChunk[];
          structured_data?: StructuredAuditData;
          summary?: string;
        };
        latency_seconds?: number;
        message?: string;
      };

      if (payload.step === 'error') {
        setState((prev) => ({
          ...prev,
          isStreaming: false,
          error: payload.message || 'Audit execution error.',
        }));
        eventSource.close();
        return;
      }

      if (payload.step === 'completed') {
        setState((prev) => ({
          ...prev,
          isStreaming: false,
          currentStep: 'completed',
          latencySeconds: payload.latency_seconds ?? null,
        }));
        eventSource.close();
        return;
      }

      setState((prev) => ({
        ...prev,
        currentStep: payload.step,
        completedSteps: prev.completedSteps.includes(payload.step)
          ? prev.completedSteps
          : [...prev.completedSteps, payload.step],
        chunks: payload.data?.retrieved_chunks ?? prev.chunks,
        structuredData: payload.data?.structured_data ?? prev.structuredData,
        summary: payload.data?.summary ?? prev.summary,
      }));
    };

    eventSource.onerror = () => {
      setState((prev) => ({
        ...prev,
        isStreaming: false,
        error: 'Real-time SSE connection interrupted.',
      }));
      eventSource.close();
    };
  }, []);

  return { ...state, startAudit };
}
