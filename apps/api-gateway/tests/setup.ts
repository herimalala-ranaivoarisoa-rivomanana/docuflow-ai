import { ConfigModule } from '@nestjs/config';
import configuration from '../config/configuration.js';

ConfigModule.forRoot({
  isGlobal: true,
  load: [configuration],
  envFilePath: '.env.test',
  ignoreEnvFile: true,
});

jest.setTimeout(30000);

global.beforeAll(async () => {
  process.env.NODE_ENV = 'test';
  process.env.DATABASE_URL = 'postgresql://docuflow_test:test_secret@localhost:5433/docuflow_test_db';
  process.env.JWT_SECRET = 'test_jwt_secret_not_for_production';
  process.env.AI_WORKER_URL = 'http://localhost:8001';
  process.env.LOG_LEVEL = 'silent';
});

global.afterAll(async () => {
  await new Promise(resolve => setTimeout(resolve, 500));
});