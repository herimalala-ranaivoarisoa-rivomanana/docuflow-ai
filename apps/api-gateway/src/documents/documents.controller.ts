import {
  Controller,
  Post,
  Get,
  Param,
  Query,
  UploadedFile,
  UseInterceptors,
  UseGuards,
  Req,
  Res,
  HttpCode,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiOperation, ApiConsumes, ApiBearerAuth, ApiQuery } from '@nestjs/swagger';
import { Response, Request } from 'express';
import { AuthGuard } from '@nestjs/passport';
import { DocumentsService } from './documents.service.js';
import { SseMessageEvent } from './documents.service.js';

/**
 * Controller for document management and AI audit execution.
 */
@ApiTags('documents')
@Controller('documents')
@UseGuards(AuthGuard('jwt'))
@ApiBearerAuth()
export class DocumentsController {
  private readonly logger = new Logger(DocumentsController.name);

  constructor(private readonly documentsService: DocumentsService) {}

  /**
   * Upload a PDF and trigger vector indexing.
   */
  @Post('upload')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FileInterceptor('file'))
  @ApiOperation({ summary: 'Upload a PDF document for indexing' })
  @ApiConsumes('multipart/form-data')
  async uploadDocument(
    @UploadedFile() file: Express.Multer.File,
    @Req() req: Request,
  ) {
    if (!file || file.mimetype !== 'application/pdf') {
      return { error: 'Only PDF files are allowed' };
    }

    const privacyMode = req.body.privacyMode === 'true';
    const filePath = `/uploads/${file.filename}`;

    return this.documentsService.ingestDocument(file.originalname, filePath, privacyMode);
  }

  /**
   * List all documents with their latest audit.
   */
  @Get()
  @ApiOperation({ summary: 'List all documents with latest audit' })
  async listDocuments() {
    return this.documentsService.listDocuments();
  }

  /**
   * Start AI audit with SSE streaming.
   */
  @Get(':id/audit/stream')
  @ApiOperation({ summary: 'Stream AI audit execution via SSE' })
  @ApiQuery({ name: 'prompt', required: true, description: 'Audit instruction' })
  async streamAudit(
    @Param('id') documentId: string,
    @Query('prompt') prompt: string,
    @Req() req: Request,
    @Res() res: Response,
  ) {
    const traceId = (req.headers['x-trace-id'] as string) || crypto.randomUUID();
    
    res.setHeader('Content-Type', 'text/event-stream');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    res.setHeader('X-Accel-Buffering', 'no');
    res.flushHeaders();

    const observable = this.documentsService.streamAudit(documentId, prompt, traceId);

    const subscription = observable.subscribe({
      next: (event: SseMessageEvent) => {
        res.write(`data: ${JSON.stringify(event.data)}\n\n`);
      },
      error: (error: Error) => {
        this.logger.error(`SSE error for ${documentId}`, error);
        res.write(`data: ${JSON.stringify({ step: 'error', message: error.message })}\n\n`);
        res.end();
      },
      complete: () => {
        res.write(`data: ${JSON.stringify({ step: 'completed' })}\n\n`);
        res.end();
      },
    });

    req.on('close', () => {
      subscription.unsubscribe();
    });
  }
}