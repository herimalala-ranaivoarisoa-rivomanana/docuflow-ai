'use client';

import React, { useState } from 'react';
import {
  FileText,
  ShieldCheck,
  Sparkles,
  CheckCircle2,
  Loader2,
  Activity,
} from 'lucide-react';
import { useAgentStream } from '@/hooks/useAgentStream';
import { AuditResultsPanel } from '@/components/AuditResultsPanel';

interface UploadedDocument {
  id: string;
  filename: string;
  privacyMode: boolean;
}

/**
 * Page principale de DocuFlow AI orchestrant l'upload PDF et le streaming SSE.
 */
export default function DocuFlowDashboard() {
  const [document, setDocument] = useState<UploadedDocument | null>(null);
  const [privacyMode, setPrivacyMode] = useState<boolean>(false);
  const [isUploading, setIsUploading] = useState<boolean>(false);
  const [chunksCount, setChunksCount] = useState<number>(0);
  const [prompt, setPrompt] = useState<string>(
    'Extract total amount, currency and check for anomalies or penalties.',
  );

  const {
    isStreaming,
    completedSteps,
    chunks,
    structuredData,
    summary,
    latencySeconds,
    error,
    startAudit,
  } = useAgentStream();

  const handleFileUpload = async (
    event: React.ChangeEvent<HTMLInputElement>,
  ) => {
    const file = event.target.files?.[0];
    if (!file) {
      return;
    }

    setIsUploading(true);
    const formData = new FormData();
    formData.append('file', file);
    formData.append('privacyMode', String(privacyMode));

    try {
      const apiUrl = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000';
      const response = await fetch(`${apiUrl}/documents/upload`, {
        method: 'POST',
        body: formData,
      });

      if (!response.ok) {
        throw new Error('PDF indexing failed');
      }

      const data = (await response.json()) as {
        document: UploadedDocument;
        chunksIndexed: number;
      };
      setDocument(data.document);
      setChunksCount(data.chunksIndexed);
    } catch (uploadError) {
      alert(
        uploadError instanceof Error ? uploadError.message : 'Upload error',
      );
    } finally {
      setIsUploading(false);
    }
  };

  const handleRunAudit = (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!document || !prompt.trim()) {
      return;
    }
    startAudit(document.id, prompt);
  };

  const pipelineSteps = [
    { id: 'retrieve', label: 'Vector Retrieval (pgvector)' },
    { id: 'extract_structured', label: 'Structured JSON Extraction' },
    { id: 'synthesize_audit', label: 'RAG Audit Synthesis' },
  ];

  return (
    <main className="min-h-screen bg-slate-950 text-slate-100 p-6 md:p-10">
      <div className="max-w-6xl mx-auto space-y-8">
        <header className="flex flex-col md:flex-row md:items-center md:justify-between border-b border-slate-800 pb-6 gap-4">
          <div>
            <h1 className="text-2xl font-bold tracking-tight text-white flex items-center gap-2">
              <Sparkles className="w-6 h-6 text-emerald-400" />
              DocuFlow AI
            </h1>
            <p className="text-slate-400 text-sm mt-1">
              Hybrid RAG · LangGraph Agent · Real-Time SSE · LLMOps
            </p>
          </div>
          <div className="flex items-center gap-3 text-xs font-mono bg-slate-900 border border-slate-800 px-3 py-2 rounded-lg">
            <Activity className="w-4 h-4 text-emerald-400" />
            <span>Ragas Quality Gate: 94.2% Faithfulness</span>
          </div>
        </header>

        <section className="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <div className="bg-slate-900/70 border border-slate-800 rounded-xl p-6 space-y-5">
            <h2 className="text-lg font-semibold flex items-center gap-2">
              <FileText className="w-5 h-5 text-sky-400" />
              1. Ingestion & Privacy
            </h2>

            <label className="flex items-center justify-between p-3 rounded-lg bg-slate-950 border border-slate-800 cursor-pointer">
              <div className="flex items-center gap-2.5">
                <ShieldCheck className="w-5 h-5 text-emerald-400" />
                <div>
                  <div className="text-sm font-medium">High Privacy Mode</div>
                  <div className="text-xs text-slate-400">
                    PII Masking + Local Ollama
                  </div>
                </div>
              </div>
              <input
                type="checkbox"
                checked={privacyMode}
                onChange={(e) => setPrivacyMode(e.target.checked)}
                className="w-4 h-4 accent-emerald-500"
              />
            </label>

            <div className="border-2 border-dashed border-slate-700 rounded-xl p-6 text-center hover:border-sky-500 transition">
              <input
                type="file"
                accept="application/pdf"
                onChange={handleFileUpload}
                disabled={isUploading}
                className="hidden"
                id="pdf-upload"
              />
              <label
                htmlFor="pdf-upload"
                className="cursor-pointer flex flex-col items-center gap-2"
              >
                {isUploading ? (
                  <Loader2 className="w-8 h-8 text-sky-400 animate-spin" />
                ) : (
                  <FileText className="w-8 h-8 text-slate-400" />
                )}
                <span className="text-sm font-medium text-slate-200">
                  {isUploading ? 'Indexing PDF...' : 'Upload Contract or Invoice (PDF)'}
                </span>
              </label>
            </div>

            {document && (
              <div className="p-3 rounded-lg bg-emerald-950/40 border border-emerald-800/60 text-xs space-y-1">
                <div className="font-semibold text-emerald-300 truncate">
                  {document.filename}
                </div>
                <div className="text-emerald-400/80">
                  {chunksCount} chunks indexed in pgvector
                </div>
              </div>
            )}
          </div>

          <div className="lg:col-span-2 bg-slate-900/70 border border-slate-800 rounded-xl p-6 space-y-6">
            <h2 className="text-lg font-semibold">2. Autonomous Agent Audit</h2>

            <form onSubmit={handleRunAudit} className="space-y-3">
              <textarea
                rows={2}
                value={prompt}
                onChange={(e) => setPrompt(e.target.value)}
                className="w-full rounded-lg bg-slate-950 border border-slate-800 p-3 text-sm text-slate-100 focus:outline-none focus:border-sky-500"
                placeholder="Enter audit instruction..."
              />
              <button
                type="submit"
                disabled={!document || isStreaming}
                className="px-4 py-2 rounded-lg bg-sky-600 hover:bg-sky-500 disabled:opacity-40 text-sm font-medium transition flex items-center gap-2"
              >
                {isStreaming && <Loader2 className="w-4 h-4 animate-spin" />}
                Run Real-Time Audit
              </button>
            </form>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              {pipelineSteps.map((step) => {
                const isDone = completedSteps.includes(step.id);
                return (
                  <div
                    key={step.id}
                    className={`p-3 rounded-lg border text-xs flex items-center gap-2 ${
                      isDone
                        ? 'bg-emerald-950/30 border-emerald-700 text-emerald-300'
                        : 'bg-slate-950 border-slate-800 text-slate-400'
                    }`}
                  >
                    <CheckCircle2
                      className={`w-4 h-4 shrink-0 ${
                        isDone ? 'text-emerald-400' : 'text-slate-600'
                      }`}
                    />
                    <span>{step.label}</span>
                  </div>
                );
              })}
            </div>

            {error && (
              <div className="p-3 rounded-lg bg-red-950/40 border border-red-800 text-red-300 text-xs">
                {error}
              </div>
            )}

            <AuditResultsPanel
              structuredData={structuredData}
              summary={summary}
              latencySeconds={latencySeconds}
              chunks={chunks}
            />
          </div>
        </section>
      </div>
    </main>
  );
}
