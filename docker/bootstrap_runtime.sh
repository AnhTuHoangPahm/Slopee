#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/venv/bin:/root/.foundry/bin:${PATH}"

log() { printf '[bootstrap_runtime] %s\n' "$*"; }

log "Waiting for MySQL on 127.0.0.1:3306..."
for _ in $(seq 1 60); do
  if mysqladmin ping -h 127.0.0.1 -u "$DB_USER" -p"$DB_PASSWORD" --silent >/dev/null 2>&1; then
    break
  fi
  sleep 1
done
mysqladmin ping -h 127.0.0.1 -u "$DB_USER" -p"$DB_PASSWORD" --silent

log "Waiting for Anvil on ${RPC_URL}..."
for _ in $(seq 1 60); do
  if cast chain-id --rpc-url "$RPC_URL" >/dev/null 2>&1; then
    break
  fi
  sleep 0.5
done
cast chain-id --rpc-url "$RPC_URL" >/dev/null

log "Deploying contracts and generating backend/.env.web3..."
/app/scripts/bootstrap.sh --no-anvil --force-env

log "Initializing clean database (${DB_NAME})..."
mysql -h 127.0.0.1 -u "$DB_USER" -p"$DB_PASSWORD" -e "DROP DATABASE IF EXISTS \`${DB_NAME}\`;"
(
  cd /app/backend
  /opt/venv/bin/python init_db.py
  /opt/venv/bin/python migrate.py up
  ADMIN_PASSWORD="$E2E_ADMIN_PASSWORD" /opt/venv/bin/python -m flask --app app seed-admin --username "$E2E_ADMIN_USER" || true
  SHIPPER_PASSWORD="$E2E_SHIPPER_PASSWORD" /opt/venv/bin/python -m flask --app app seed-shipper --username "$E2E_SHIPPER_USER" || true
)

log "Starting backend, indexer, scheduler, and frontend..."
supervisorctl -c /app/docker/supervisord.conf start backend indexer scheduler frontend

log "Running demo initialization..."
/opt/venv/bin/python /app/docker/init_demo.py
