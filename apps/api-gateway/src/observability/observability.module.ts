import { IncomingMessage } from 'node:http';
import { Module } from '@nestjs/common';
import { LoggerModule } from 'nestjs-pino';
import {
  PrometheusModule,
  makeCounterProvider,
  makeHistogramProvider,
} from '@willsoto/nestjs-prometheus';

/**
 * Module central d'observabilité fournissant la journalisation structurée JSON
 * et l'exposition des métriques applicatives et IA au format Prometheus.
 */
@Module({
  imports: [
    LoggerModule.forRoot({
      pinoHttp: {
        level: process.env.LOG_LEVEL || 'info',
        transport:
          process.env.NODE_ENV !== 'production'
            ? { target: 'pino-pretty', options: { singleLine: true } }
            : undefined,
        customProps: (req: IncomingMessage & { id?: string | number }) => ({
          traceId: req.headers['x-trace-id'] || req.id,
        }),
      },
    }),
    PrometheusModule.register({
      path: '/metrics',
      defaultMetrics: {
        enabled: true,
      },
    }),
  ],
  providers: [
    makeCounterProvider({
      name: 'docuflow_ai_audits_total',
      help: 'Nombre total d audits documentaires exécutés par les agents IA',
      labelNames: ['status', 'privacy_mode'],
    }),
    makeHistogramProvider({
      name: 'docuflow_ai_latency_seconds',
      help: 'Latence des requêtes vers le microservice Python AI Worker',
      buckets: [0.5, 1, 2, 5, 10, 30],
    }),
  ],
  exports: [LoggerModule, PrometheusModule],
})
export class ObservabilityModule {}
