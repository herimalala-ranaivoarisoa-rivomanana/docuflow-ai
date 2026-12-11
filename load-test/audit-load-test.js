import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend, Counter } from 'k6/metrics';

export const options = {
  stages: [
    { duration: '30s', target: 10 },
    { duration: '1m', target: 50 },
    { duration: '2m', target: 100 },
    { duration: '1m', target: 50 },
    { duration: '30s', target: 10 },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    http_req_duration: ['p(95)<2000'],
    http_req_failed: ['rate<0.05'],
    audit_duration: ['p(95)<30000'],
    audit_success_rate: ['rate>0.95'],
  },
};

const auditSuccessRate = new Rate('audit_success_rate');
const auditDuration = new Trend('audit_duration');
const auditCounter = new Counter('audit_total');

const API_URL = __ENV.API_URL || 'http://localhost:4000';
const AI_WORKER_URL = __ENV.AI_WORKER_URL || 'http://localhost:8000';

function getRandomPrompt() {
  const prompts = [
    'Extract total amount, currency and check for anomalies',
    'What are the payment terms and penalties in this contract?',
    'Identify all financial figures and verify consistency',
    'Extract supplier and client information',
    'Check for unusual clauses or risk factors',
    'Summarize key obligations and deadlines',
    'Find all dates and monetary amounts',
    'Analyze tax calculations and compliance',
  ];
  return prompts[Math.floor(Math.random() * prompts.length)];
}

export function setup() {
  // Upload a test document and return document ID
  const pdfContent = `%PDF-1.4
1 0 obj
<</Type /Catalog /Pages 2 0 R>>
endobj
2 0 obj
<</Type /Pages /Kids [3 0 R] /Count 1>>
endobj
3 0 obj
<</Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R>>
endobj
4 0 obj
<</Length 100>>
stream
BT /F1 12 Tf 100 700 Td (Invoice INV-2024-001 Total: 2500.00 EUR Payment Terms: Net 30) Tj ET
endstream
endobj
xref
0 5
0000000000 65535 f
0000000009 00000 n
0000000058 00000 n
0000000115 00000 n
0000000216 00000 n
trailer
<</Size 5 /Root 1 0 R>>
startxref
310
%%EOF`;

  const formData = {
    file: http.file(pdfContent, 'load-test-invoice.pdf', 'application/pdf'),
    privacyMode: 'false',
  };

  const uploadRes = http.post(`${API_URL}/documents/upload`, formData);
  
  check(uploadRes, {
    'upload status 201': (r) => r.status === 201,
    'upload has document': (r) => r.json('document.id') !== undefined,
  });

  if (uploadRes.status !== 201) {
    throw new Error(`Failed to upload test document: ${uploadRes.status}`);
  }

  const documentId = uploadRes.json('document.id');
  return { documentId };
}

export default function (data) {
  const documentId = data.documentId;
  const prompt = getRandomPrompt();

  // Start audit stream
  const startTime = new Date();
  
  const auditRes = http.get(`${API_URL}/documents/${documentId}/audit/stream`, {
    params: { prompt },
    headers: {
      Accept: 'text/event-stream',
      'Cache-Control': 'no-cache',
    },
    timeout: '120s',
    responseType: 'text',
  });

  const duration = new Date() - startTime;
  auditDuration.add(duration);
  auditCounter.add(1);

  const success = check(auditRes, {
    'audit status 200': (r) => r.status === 200,
    'audit has SSE stream': (r) => r.body && r.body.includes('data:'),
    'audit completes': (r) => r.body && r.body.includes('"step":"completed"'),
  });

  auditSuccessRate.add(success);

  if (!success) {
    console.log(`Audit failed for document ${documentId}: ${auditRes.status}`);
    console.log(`Response: ${auditRes.body?.substring(0, 500)}`);
  }

  sleep(Math.random() * 5 + 2);
}

export function teardown(data) {
  // Cleanup if needed
  console.log(`Load test completed for document ${data.documentId}`);
}