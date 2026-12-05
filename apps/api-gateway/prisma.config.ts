import 'dotenv/config';
import { defineConfig, env } from 'prisma/config';

/**
 * Configuration centrale de Prisma ORM v7 pour la gestion des migrations et de la source de données.
 * @type {import('prisma/config').PrismaConfig}
 */
export default defineConfig({
  schema: 'prisma/schema.prisma',
  migrations: {
    path: 'prisma/migrations',
  },
  datasource: {
    url: env('DATABASE_URL'),
  },
});
