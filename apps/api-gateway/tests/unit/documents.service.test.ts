import { Test, TestingModule } from '@nestjs/testing';
import { DocumentsService } from '../src/documents/documents.service.js';
import { PrismaService } from '../src/prisma/prisma.service.js';
import { DocStatus } from '../src/generated/prisma/client.js';

describe('DocumentsService', () => {
  let service: DocumentsService;
  let prisma: PrismaService;

  const mockPrisma = {
    document: {
      create: jest.fn(),
      findUnique: jest.fn(),
      findMany: jest.fn(),
      update: jest.fn(),
    },
    auditRun: {
      create: jest.fn(),
    },
  };

  const mockFetch = jest.fn();
  global.fetch = mockFetch;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        DocumentsService,
        { provide: PrismaService, useValue: mockPrisma },
      ],
    }).compile();

    service = module.get<DocumentsService>(DocumentsService);
    prisma = module.get<PrismaService>(PrismaService);
    
    jest.clearAllMocks();
    mockFetch.mockReset();
  });

  describe('ingestDocument', () => {
    it('should create document and call AI worker for indexing', async () => {
      const mockDocument = {
        id: 'doc-123',
        filename: 'test.pdf',
        filePath: '/uploads/test.pdf',
        privacyMode: false,
        status: DocStatus.PROCESSING,
        createdAt: new Date(),
      };

      mockPrisma.document.create.mockResolvedValue(mockDocument);
      mockFetch.mockResolvedValue({
        ok: true,
        json: () => Promise.resolve({ chunks_indexed: 10 }),
      });
      mockPrisma.document.update.mockResolvedValue({
        ...mockDocument,
        status: DocStatus.INDEXED,
      });

      const result = await service.ingestDocument('test.pdf', '/uploads/test.pdf', false);

      expect(mockPrisma.document.create).toHaveBeenCalledWith({
        data: {
          filename: 'test.pdf',
          filePath: '/uploads/test.pdf',
          privacyMode: false,
          status: DocStatus.PROCESSING,
        },
      });
      expect(mockFetch).toHaveBeenCalledWith(
        expect.stringContaining('/ingest'),
        expect.objectContaining({
          method: 'POST',
          body: JSON.stringify({
            document_id: 'doc-123',
            file_path: '/uploads/test.pdf',
            privacy_mode: false,
          }),
        })
      );
      expect(result).toEqual({
        document: expect.objectContaining({ status: DocStatus.INDEXED }),
        chunksIndexed: 10,
      });
    });

    it('should mark document as FAILED on AI worker error', async () => {
      const mockDocument = {
        id: 'doc-123',
        filename: 'test.pdf',
        filePath: '/uploads/test.pdf',
        privacyMode: false,
        status: DocStatus.PROCESSING,
        createdAt: new Date(),
      };

      mockPrisma.document.create.mockResolvedValue(mockDocument);
      mockFetch.mockRejectedValue(new Error('AI Worker unavailable'));

      await expect(service.ingestDocument('test.pdf', '/uploads/test.pdf', false))
        .rejects.toThrow('AI Worker unavailable');

      expect(mockPrisma.document.update).toHaveBeenCalledWith({
        where: { id: 'doc-123' },
        data: { status: DocStatus.FAILED },
      });
    });
  });

  describe('listDocuments', () => {
    it('should return documents with latest audit', async () => {
      const mockDocuments = [
        {
          id: 'doc-1',
          filename: 'doc1.pdf',
          audits: [{ id: 'audit-1', summary: 'Audit 1' }],
        },
        {
          id: 'doc-2',
          filename: 'doc2.pdf',
          audits: [],
        },
      ];

      mockPrisma.document.findMany.mockResolvedValue(mockDocuments);

      const result = await service.listDocuments();

      expect(mockPrisma.document.findMany).toHaveBeenCalledWith({
        orderBy: { createdAt: 'desc' },
        include: { audits: { orderBy: { createdAt: 'desc' }, take: 1 } },
      });
      expect(result).toEqual(mockDocuments);
    });
  });

  describe('streamAudit', () => {
    it('should return an Observable', () => {
      const observable = service.streamAudit('doc-123', 'test prompt', 'trace-123');
      expect(observable).toBeDefined();
      expect(typeof observable.subscribe).toBe('function');
    });
  });
});