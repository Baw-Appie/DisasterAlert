FROM mcr.microsoft.com/devcontainers/javascript-node:1-24-bookworm

RUN apt-get update \
  && apt-get install -y --no-install-recommends postgresql-client \
  && rm -rf /var/lib/apt/lists/* \
  && corepack enable \
  && corepack prepare pnpm@12.18.0 --activate
