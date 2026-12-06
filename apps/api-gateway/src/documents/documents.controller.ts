import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Headers,
  Param,
  Post,
  Query,
  Sse,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import { randomUUID } from 'node:crypto';
import { extname, resolve } from 'node:path';
import { mkdirSync } from 'node:fs';
import { Observable } from 'rxjs';
import { DocumentsService, SseMessageEvent } from './documents.service.js';

const UPLOAD_DIR = resolve(process.env.UPLOAD_DIR || '/app/uploads');

@Controller('documents')
export class DocumentsController {
  constructor(private readonly documentsService: DocumentsService) {
    mkdirSync(UPLOAD_DIR, { recursive: true });
  }

  @Post('upload')
  @UseInterceptors(
    FileInterceptor('file', {
      storage: diskStorage({
        destination: (_req, _file, callback) => {
          mkdirSync(UPLOAD_DIR, { recursive: true });
          callback(null, UPLOAD_DIR);
        },
        filename: (_req, file, callback) => {
          const uniqueName = `${randomUUID()}${extname(file.originalname)}`;
          callback(null, uniqueName);
        },
      }),
      fileFilter: (_req, file, callback) => {
        if (file.mimetype !== 'application/pdf') {
          callback(
            new BadRequestException('Seuls les fichiers PDF sont acceptés'),
            false,
          );
          return;
        }
        callback(null, true);
      },
    }),
  )
  async uploadDocument(
    @UploadedFile() file: Express.Multer.File,
    @Body('privacyMode') privacyMode?: string,
  ): Promise<object> {
    if (!file) {
      throw new BadRequestException('Aucun fichier PDF fourni');
    }

    const isPrivacyEnabled = privacyMode === 'true';
    return this.documentsService.ingestDocument(
      file.originalname,
      file.path,
      isPrivacyEnabled,
    );
  }

  @Get()
  async getDocuments(): Promise<object[]> {
    return this.documentsService.listDocuments();
  }

  @Sse(':id/audit/stream')
  streamAudit(
    @Param('id') id: string,
    @Query('prompt') prompt: string,
    @Headers('x-trace-id') traceId?: string,
  ): Observable<SseMessageEvent> {
    if (!prompt || prompt.trim().length === 0) {
      throw new BadRequestException('Le paramètre prompt est obligatoire');
    }

    const resolvedTraceId = traceId || randomUUID();
    return this.documentsService.streamAudit(id, prompt, resolvedTraceId);
  }
}
