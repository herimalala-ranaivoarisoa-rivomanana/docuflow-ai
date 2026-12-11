import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { configuration } from './config/configuration.js';
import { PrismaService } from './prisma/prisma.service.js';
import { AuthModule } from './auth/auth.module.js';
import { DocumentsModule } from './documents/documents.module.js';
import { ObservabilityModule } from './observability/observability.module.js';

/**
 * NestJS application root module.
 * Configures dependency injection, modules, and global configuration.
 */
@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      load: [configuration],
      envFilePath: ['.env.local', '.env'],
      cache: true,
    }),
    AuthModule,
    DocumentsModule,
    ObservabilityModule,
  ],
  providers: [PrismaService],
  exports: [PrismaService],
})
export class AppModule {}