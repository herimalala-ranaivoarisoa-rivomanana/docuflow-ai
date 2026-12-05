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

const UPLOAD_DIR = resolve('/app/uploads');

/**
 * Contrôleur REST et Server-Sent Events (SSE) exposant les opérations documentaires.
 */
@Controller('documents')
export class DocumentsController {
  constructor(private readonly documentsService: DocumentsService) {
    mkdirSync(UPLOAD_DIR, { recursive: true });
  }

  /**
   * Téléverse un fichier PDF et déclenche son indexation vectorielle.
   * @param {Express.Multer.File} file Fichier PDF transmis en multipart/form-data.
   * @param {string} privacyMode Indicateur booléen sous forme de chaîne ('true' | 'false').
   * @returns {Promise<object>} Métadonnées du document indexé.
   */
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

  /**
   * Récupère la liste des documents et leurs derniers résultats d'audit.
   * @returns {Promise<object[]>} Liste des documents.
   */
  @Get()
  async getDocuments(): Promise<object[]> {
    return this.documentsService.listDocuments();
  }

  /**
   * Ouvre un flux Server-Sent Events (SSE) pour suivre l'exécution de l'agent IA en direct.
   * @param {string} id Identifiant du document cible.
   * @param {string} prompt Question ou instruction d'audit.
   * @param {string} traceId Identifiant de corrélation HTTP optionnel.
   * @returns {Observable<SseMessageEvent>} Flux d'événements temps réel.
   */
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
