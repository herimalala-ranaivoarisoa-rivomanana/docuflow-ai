import { Module } from '@nestjs/common';
import { ObservabilityModule } from './observability/observability.module.js';
import { PrismaService } from './prisma/prisma.service.js';
import { DocumentsController } from './documents/documents.controller.js';
import { DocumentsService } from './documents/documents.service.js';

/**
 * Module racine de l'API Gateway assemblant la persistance, l'observabilité et les domaines métiers.
 */
@Module({
  imports: [ObservabilityModule],
  controllers: [DocumentsController],
  providers: [PrismaService, DocumentsService],
})
export class AppModule {}
