import { Injectable, Logger, NotFoundException } from '@nestjs/common';
import { InjectMetric } from '@willsoto/nestjs-prometheus';
import { Counter, Histogram } from '@prometheus-io/client';
import { Prisma, DocStatus } from '../generated/prisma/client.js';
import { Observable, Subscriber } from 'rxjs';
import { PrismaService } from '../prisma/prisma.service.js';

export interface SseMessageEvent {
  data: string | object;
}

/**
 * Business service orchestrating document ingestion, AI audit streaming,
 * and external automation triggering via n8n webhook.
 */
@Injectable()
export class DocumentsService {
  private readonly logger = new Logger(DocumentsService.name);
  private readonly aiWorkerUrl =
    process.env.AI_WORKER_URL || 'http://localhost:8000';
  private readonly n8nWebhookUrl = process.env.N8N_WEBHOOK_URL;

  constructor(
    private readonly prisma: PrismaService,
    @InjectMetric('docuflow_ai_audits_total')
    private readonly auditsCounter: Counter<string>,
    @InjectMetric('docuflow_ai_latency_seconds')
    private readonly latencyHistogram: Histogram<string>,
  ) {}

  /**
   * Register a PDF document in database and trigger vector indexing.
   * @param filename Original uploaded filename
   * @param filePath Physical file path on shared volume
   * @param privacyMode Enable local Ollama mode and PII masking
   * @returns Created document and indexing status
   */
  async ingestDocument(
    filename: string,
    filePath: string,
    privacyMode: boolean,
  ): Promise<object> {
    const document = await this.prisma.document.create({
      data: {
        filename,
        filePath,
        privacyMode,
        status: DocStatus.PROCESSING,
      },
    });

    try {
      const response = await fetch(`${this.aiWorkerUrl}/ingest`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          document_id: document.id,
          file_path: filePath,
          privacy_mode: privacyMode,
        }),
      });

      if (!response.ok) {
        throw new Error(`AI Worker HTTP ${response.status}`);
      }

      const result = (await response.json()) as { chunks_indexed: number };

      const updatedDoc = await this.prisma.document.update({
        where: { id: document.id },
        data: { status: DocStatus.INDEXED },
      });

      this.logger.log(
        `Document ${document.id} indexed (${result.chunks_indexed} chunks)`,
      );

      return {
        document: updatedDoc,
        chunksIndexed: result.chunks_indexed,
      };
    } catch (error) {
      await this.prisma.document.update({
        where: { id: document.id },
        data: { status: DocStatus.FAILED },
      });
      this.logger.error(`Document ingestion failed ${document.id}`, error);
      throw error;
    }
  }

  /**
   * List all registered documents with their latest audit.
   * @returns Ordered list of documents
   */
  async listDocuments(): Promise<object[]> {
    return this.prisma.document.findMany({
      orderBy: { createdAt: 'desc' },
      include: {
        audits: {
          orderBy: { createdAt: 'desc' },
          take: 1,
        },
      },
    });
  }

  /**
   * Execute AI audit with SSE streaming and trigger n8n if human review required.
   * @param documentId Document ID to audit
   * @param prompt Audit instruction or question
   * @param traceId Distributed trace ID
   * @returns Real-time event stream for client
   */
  streamAudit(
    documentId: string,
    prompt: string,
    traceId: string,
  ): Observable<SseMessageEvent> {
    return new Observable((subscriber: Subscriber<SseMessageEvent>) => {
      void this.executeAuditStream(documentId, prompt, traceId, subscriber);
    });
  }

  /**
   * Consume HTTP stream from Python worker and persist final audit results.
   * @param documentId Document ID
   * @param prompt Audit question
   * @param traceId Trace ID
   * @param subscriber RxJS subscriber for SSE stream
   */
  private async executeAuditStream(
    documentId: string,
    prompt: string,
    traceId: string,
    subscriber: Subscriber<SseMessageEvent>,
  ): Promise<void> {
    const startTime = performance.now();
    let privacyMode = false;

    try {
      const document = await this.prisma.document.findUnique({
        where: { id: documentId },
      });

      if (!document) {
        throw new NotFoundException(`Document ${documentId} not found`);
      }

      privacyMode = document.privacyMode;

      const response = await fetch(`${this.aiWorkerUrl}/audit/stream`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-trace-id': traceId,
        },
        body: JSON.stringify({
          document_id: documentId,
          prompt,
          privacy_mode: privacyMode,
        }),
      });

      if (!response.ok || !response.body) {
        throw new Error(`AI Worker stream error: ${response.status}`);
      }

      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = '';
      let structuredData: Record<string, unknown> | null = null;
      let summary = '';

      while (true) {
        const { done, value } = await reader.read();
        if (done) {
          break;
        }

        buffer += decoder.decode(value, { stream: true });
        const events = buffer.split('\n\n');
        buffer = events.pop() || '';

        for (const rawEvent of events) {
          if (!rawEvent.startsWith('data: ')) {
            continue;
          }

          const jsonString = rawEvent.slice(6);
          const parsed = JSON.parse(jsonString) as {
            step: string;
            data?: Record<string, unknown>;
          };

          if (
            parsed.step === 'extract_structured' &&
            parsed.data?.structured_data
          ) {
            structuredData = parsed.data.structured_data as Record<
              string,
              unknown
            >;
          }

          if (parsed.step === 'synthesize_audit' && parsed.data?.summary) {
            summary = String(parsed.data.summary);
          }

          subscriber.next({ data: parsed });
        }
      }

      const latencySeconds = (performance.now() - startTime) / 1000;
      this.latencyHistogram.observe(latencySeconds);
      this.auditsCounter.inc({
        status: 'success',
        privacy_mode: String(privacyMode),
      });

      const webhookSent = await this.triggerN8nIfRequired(
        documentId,
        document.filename,
        structuredData,
        summary,
      );

      await this.prisma.auditRun.create({
        data: {
          documentId,
          prompt,
          structuredData: structuredData
            ? (structuredData as Prisma.InputJsonValue)
            : Prisma.JsonNull,
          summary,
          webhookSent,
          traceId,
          latencyMs: Math.round(latencySeconds * 1000),
        },
      });

      subscriber.complete();
    } catch (error) {
      this.auditsCounter.inc({
        status: 'error',
        privacy_mode: String(privacyMode),
      });
      this.logger.error(`Error during SSE audit (${traceId})`, error);
      subscriber.next({
        data: {
          step: 'error',
          message:
            error instanceof Error ? error.message : 'Erreur interne audit',
        },
      });
      subscriber.complete();
    }
  }

  /**
   * Send structured alert to n8n webhook when anomaly detected.
   * @param documentId Audited document ID
   * @param filename Source filename
   * @param structuredData JSON data extracted by agent
   * @param summary Audit summary text
   * @returns True if n8n webhook triggered successfully
   */
  private async triggerN8nIfRequired(
    documentId: string,
    filename: string,
    structuredData: Record<string, unknown> | null,
    summary: string,
  ): Promise<boolean> {
    if (!this.n8nWebhookUrl || !structuredData) {
      return false;
    }

    const requiresReview = Boolean(structuredData.requires_human_review);
    const anomalies = Array.isArray(structuredData.anomalies_detected)
      ? structuredData.anomalies_detected
      : [];

    if (!requiresReview && anomalies.length === 0) {
      return false;
    }

    try {
      const response = await fetch(this.n8nWebhookUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          event: 'docuflow.audit.anomaly_detected',
          documentId,
          filename,
          structuredData,
          summary,
          timestamp: new Date().toISOString(),
        }),
      });
      return response.ok;
    } catch (error) {
      this.logger.warn(`n8n webhook unreachable for ${documentId}`, error);
      return false;
    }
  }
}
