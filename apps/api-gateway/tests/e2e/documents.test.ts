import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import * as request from 'supertest';
import { AppModule } from '../src/app.module.js';
import { PrismaService } from '../src/prisma/prisma.service.js';

describe('DocumentsController (e2e)', () => {
  let app: INestApplication;
  let prisma: PrismaService;
  let authToken: string;

  beforeAll(async () => {
    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleFixture.createNestApplication();
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
    await app.init();

    prisma = app.get(PrismaService);

    // Create test user and get token
    const loginResponse = await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email: 'test@docuflow.ai', password: 'testpassword123' });
    
    authToken = loginResponse.body.access_token;
  });

  afterAll(async () => {
    await prisma.cleanDatabase();
    await app.close();
  });

  describe('/documents (POST)', () => {
    it('should upload a PDF document', () => {
      return request(app.getHttpServer())
        .post('/documents/upload')
        .set('Authorization', `Bearer ${authToken}`)
        .attach('file', Buffer.from('%PDF-1.4 test content'), 'test.pdf')
        .field('privacyMode', 'false')
        .expect(201)
        .expect((res) => {
          expect(res.body.document).toBeDefined();
          expect(res.body.document.filename).toBe('test.pdf');
          expect(res.body.document.status).toBe('PROCESSING');
          expect(res.body.chunksIndexed).toBeGreaterThanOrEqual(0);
        });
    });

    it('should reject non-PDF files', () => {
      return request(app.getHttpServer())
        .post('/documents/upload')
        .set('Authorization', `Bearer ${authToken}`)
        .attach('file', Buffer.from('not a pdf'), 'test.txt')
        .field('privacyMode', 'false')
        .expect(400);
    });
  });

  describe('/documents (GET)', () => {
    it('should list all documents', () => {
      return request(app.getHttpServer())
        .get('/documents')
        .set('Authorization', `Bearer ${authToken}`)
        .expect(200)
        .expect((res) => {
          expect(Array.isArray(res.body)).toBe(true);
        });
    });
  });

  describe('/documents/:id/audit/stream (GET)', () => {
    let documentId: string;

    beforeAll(async () => {
      const uploadResponse = await request(app.getHttpServer())
        .post('/documents/upload')
        .set('Authorization', `Bearer ${authToken}`)
        .attach('file', Buffer.from('%PDF-1.4 test content for audit'), 'audit-test.pdf')
        .field('privacyMode', 'false');
      
      documentId = uploadResponse.body.document.id;
    });

    it('should stream audit events via SSE', (done) => {
      const req = request(app.getHttpServer())
        .get(`/documents/${documentId}/audit/stream`)
        .set('Authorization', `Bearer ${authToken}`)
        .query({ prompt: 'Extract total amount and check for anomalies' })
        .set('Accept', 'text/event-stream')
        .expect(200);

      let eventCount = 0;
      let receivedComplete = false;

      req.on('response', (res) => {
        res.on('data', (chunk) => {
          const lines = chunk.toString().split('\n\n');
          for (const line of lines) {
            if (line.startsWith('data: ')) {
              eventCount++;
              try {
                const event = JSON.parse(line.slice(6));
                if (event.step === 'completed') {
                  receivedComplete = true;
                }
              } catch (e) {
                // Ignore parse errors for partial chunks
              }
            }
          }
        });

        res.on('end', () => {
          expect(eventCount).toBeGreaterThan(0);
          expect(receivedComplete).toBe(true);
          done();
        });
      });
    }, 60000);
  });
});