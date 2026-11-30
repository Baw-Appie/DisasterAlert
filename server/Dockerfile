FROM node:24-slim

RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates openssl \
  && rm -rf /var/lib/apt/lists/* \
  && corepack enable \
  && corepack prepare pnpm@12.18.0 --activate

WORKDIR /app

COPY package.json pnpm-lock.yaml pnpm-workspace.yaml prisma.config.js ./
COPY prisma ./prisma

RUN pnpm install --frozen-lockfile && pnpm run prisma:generate

COPY src ./src

RUN chown -R node:node /app
USER node

EXPOSE 3000

CMD ["sh", "-c", "pnpm exec prisma migrate deploy && node src/index.js"]
