import { registerAs } from '@nestjs/config';

export default registerAs('app', () => ({
  nodeEnv: process.env.NODE_ENV || 'development',
  port: parseInt(process.env.PORT || '4000', 10),
  corsOrigin: process.env.CORS_ORIGIN || 'http://localhost:3000',
  logLevel: process.env.LOG_LEVEL || 'info',
  
  database: {
    url: process.env.DATABASE_URL || 'postgresql://docuflow:supersecret@localhost:5432/docuflow_db',
  },
  
  aiWorker: {
    url: process.env.AI_WORKER_URL || 'http://localhost:8000',
    timeout: parseInt(process.env.AI_WORKER_TIMEOUT || '300000', 10),
  },
  
  n8n: {
    webhookUrl: process.env.N8N_WEBHOOK_URL || '',
  },
  
  jwt: {
    secret: process.env.JWT_SECRET || 'dev_jwt_secret_a_changer_en_production',
    expiresIn: process.env.JWT_EXPIRES_IN || '24h',
    refreshExpiresIn: process.env.JWT_REFRESH_EXPIRES_IN || '7d',
  },
  
  bcrypt: {
    rounds: parseInt(process.env.BCRYPT_ROUNDS || '12', 10),
  },
}));