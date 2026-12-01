#!/usr/bin/env bash
set -euo pipefail

WORKSPACE_DIR="/workspaces/DisasterAlert"
SERVER_DIR="${WORKSPACE_DIR}/server"

if [ -d "${SERVER_DIR}/node_modules" ]; then
  sudo chown -R "$(id -u):$(id -g)" "${SERVER_DIR}/node_modules"
fi

if [ ! -f "${SERVER_DIR}/.env" ]; then
  cat <<'EOF' > "${SERVER_DIR}/.env"
HOST=0.0.0.0
PORT=3000
DATABASE_URL=postgresql://postgres:postgres@postgres:5432/disaster_alert?schema=public
APNS_ENVIRONMENT=sandbox
TRUST_PROXY=true
TEST_PUSH_API_KEY=devcontainer-local-test-push-api-key-00000000
# APNS_TEAM_ID=YOUR_TEAM_ID
# APNS_KEY_ID=YOUR_KEY_ID
# APNS_TOPIC=com.example.app
# APNS_PRIVATE_KEY_PATH=/run/secrets/AuthKey_YOUR_KEY_ID.p8
EOF
fi

cd "${SERVER_DIR}"
pnpm install --frozen-lockfile
pnpm run prisma:generate

until pg_isready -h postgres -p 5432 -U postgres >/dev/null 2>&1; do
  echo "Waiting for PostgreSQL..."
  sleep 1
done

pnpm run prisma:migrate:deploy
