import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

export const errorRate = new Rate('errors');
export const auditLatency = new Trend('audit_latency');
export const sseConnectTime = new Trend('sse_connect_time');

export const options = {
  stages: [
    { duration: '2m', target: 10 },
    { duration: '5m', target: 10 },
    { duration: '2m', target: 20 },
    { duration: '5m', target: 20 },
    { duration: '2m', target: 0 },
  ],
  thresholds: {
    http_req_duration: ['p(95)<10000'],
    errors: ['rate<0.05'],
    sse_connect_time: ['p(95)<2000'],
  },
};

const BASE_URL = __ENV.API_URL || 'http://localhost:4000';
const TEST_PDF = `%PDF-1.4\n%Test invoice for load testing\nTotal: 1,000.00 EUR\n%%EOF`;

export default function () {
  const formData = {
    file: http.file(TEST_PDF, 'load-test.pdf', 'application/pdf'),
    privacyMode: 'false',
  };
  
  const uploadRes = http.post(`${BASE_URL}/documents/upload`, formData, { tags: { name: 'upload' } });
  
  check(uploadRes, {
    'upload status 201': (r) => r.status === 201,
    'has document id': (r) => r.json('document.id') !== undefined,
  }) || errorRate.add(1);
  
  const documentId = uploadRes.json('document.id');
  if (!documentId) return;

  const sseStart = new Date();
  const auditRes = http.get(
    `${BASE_URL}/documents/${documentId}/audit/stream?prompt=Extract%20total%20amount%20and%20anomalies`,
    {
      headers: { Accept: 'text/event-stream' },
      responseType: 'text',
      tags: { name: 'audit_stream' },
    }
  );
  
  const sseConnect = new Date() - sseStart;
  sseConnectTime.add(sseConnect);
  
  check(auditRes, {
    'audit status 200': (r) => r.status === 200,
    'sse content-type': (r) => r.headers['Content-Type']?.includes('text/event-stream'),
  }) || errorRate.add(1);

  const events = auditRes.body.split('\n\n').filter(e => e.startsWith('data: '));
  const completedEvent = events.find(e => e.includes('"step":"completed"'));
  
  if (completedEvent) {
    try {
      const data = JSON.parse(completedEvent.replace('data: ', ''));
      if (data.latency_seconds) {
        auditLatency.add(data.latency_seconds * 1000);
      }
    } catch (e) {}
  }

  sleep(1);
}
