FROM node:20-alpine AS base

WORKDIR /app

RUN apk add --no-cache python3 make g++

FROM base AS deps

COPY package*.json ./
RUN npm ci --only=production

FROM base AS builder

COPY package*.json ./
RUN npm ci

COPY prisma ./prisma/
RUN npx prisma generate

COPY . .
RUN npm run build

FROM base AS runner

ENV NODE_ENV=production

COPY --from=deps /app/node_modules ./node_modules
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/prisma ./prisma
COPY --from=builder /app/package.json ./

EXPOSE 4000

CMD ["node", "dist/main.js"]