'use client';

import React from 'react';
import { AlertTriangle } from 'lucide-react';
import type {
  RetrievedChunk,
  StructuredAuditData,
} from '@/hooks/useAgentStream';

interface AuditResultsPanelProps {
  structuredData: StructuredAuditData | null;
  summary: string;
  latencySeconds: number | null;
  chunks: RetrievedChunk[];
}

/**
 * Affiche les données JSON extraites par l'agent, le rapport synthétique
 * ainsi que les segments sources extraits de pgvector.
 */
export function AuditResultsPanel({
  structuredData,
  summary,
  latencySeconds,
  chunks,
}: AuditResultsPanelProps) {
  return (
    <div className="space-y-6">
      {structuredData && (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div className="p-4 rounded-lg bg-slate-950 border border-slate-800 space-y-2">
            <div className="text-xs font-semibold uppercase tracking-wider text-slate-400">
              JSON Output
            </div>
            <pre className="text-xs text-sky-300 overflow-x-auto">
              {JSON.stringify(structuredData, null, 2)}
            </pre>
            {structuredData.requires_human_review && (
              <div className="flex items-center gap-1.5 text-xs text-amber-400 pt-1">
                <AlertTriangle className="w-4 h-4" />
                <span>n8n Webhook Triggered</span>
              </div>
            )}
          </div>

          <div className="p-4 rounded-lg bg-slate-950 border border-slate-800 space-y-2">
            <div className="flex items-center justify-between">
              <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
                Audit Report
              </span>
              {latencySeconds !== null && (
                <span className="text-xs font-mono text-emerald-400">
                  {latencySeconds}s
                </span>
              )}
            </div>
            <p className="text-sm text-slate-200 leading-relaxed whitespace-pre-line">
              {summary}
            </p>
          </div>
        </div>
      )}

      {chunks.length > 0 && (
        <div className="space-y-2">
          <div className="text-xs font-semibold uppercase tracking-wider text-slate-400">
            RAG Sources ({chunks.length})
          </div>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
            {chunks.map((chunk) => (
              <div
                key={chunk.chunk_id}
                className="p-3 rounded-lg bg-slate-950 border border-slate-800 text-xs space-y-1"
              >
                <div className="flex justify-between font-mono text-sky-400">
                  <span>Page {chunk.page_number}</span>
                  <span>{(chunk.similarity * 100).toFixed(1)}%</span>
                </div>
                <p className="text-slate-400 line-clamp-3">{chunk.content}</p>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
