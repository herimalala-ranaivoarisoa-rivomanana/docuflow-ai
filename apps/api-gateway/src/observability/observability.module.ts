import { IncomingMessage } from 'node:http';
import { Module } from '@nestjs/common';
import { LoggerModule } from 'nestjs-pino';
import {
  PrometheusModule,
  makeCounterProvider,
  makeHistogramProvider,
} from '@willsoto/nestjs-prometheus';

/**
 * Central observability module providing structured JSON logging
 * and application/AI metrics exposure in Prometheus format.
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
      help: 'Total number of document audits executed by AI agents',
      labelNames: ['status', 'privacy_mode'],
    }),
    makeHistogramProvider({
      name: 'docuflow_ai_latency_seconds',
      help: 'Latency of requests to Python AI Worker microservice',
      buckets: [0.5, 1, 2, 5, 10, 30],
    }),
  ],
  exports: [LoggerModule, PrometheusModule],
})
export class ObservabilityModule {}
