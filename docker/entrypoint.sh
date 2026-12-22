#!/usr/bin/env bash
set -euo pipefail

export SLOPEE_ENV="${SLOPEE_ENV:-test}"
export SECRET_KEY="${SECRET_KEY:-slopee-demo-secret-key}"
export DB_HOST="${DB_HOST:-127.0.0.1}"
export DB_USER="${DB_USER:-root}"
export DB_PASSWORD="${DB_PASSWORD:-slopee}"
export DB_NAME="${DB_NAME:-slopee_db}"
export RPC_URL="${RPC_URL:-http://127.0.0.1:8545}"
export CHAIN_ID="${CHAIN_ID:-31337}"
export WALLET_LINK_DOMAIN="${WALLET_LINK_DOMAIN:-localhost:5173}"
export AUTO_RELEASE_SECONDS="${AUTO_RELEASE_SECONDS:-5}"
export QUOTE_SWEEP_SECONDS="${QUOTE_SWEEP_SECONDS:-10}"
export DISPUTE_SIG_EXPIRY_SECONDS="${DISPUTE_SIG_EXPIRY_SECONDS:-30}"
export E2E_ADMIN_USER="${E2E_ADMIN_USER:-e2e_admin}"
export E2E_ADMIN_PASSWORD="${E2E_ADMIN_PASSWORD:-E2eAdminPass#2026}"
export E2E_SHIPPER_USER="${E2E_SHIPPER_USER:-e2e_shipper}"
export E2E_SHIPPER_PASSWORD="${E2E_SHIPPER_PASSWORD:-E2eShipperPass#2026}"
export PRELINK_DEMO_WALLETS="${PRELINK_DEMO_WALLETS:-1}"
export PATH="/opt/venv/bin:/root/.foundry/bin:${PATH}"

rm -f /app/deployments/local.json /app/frontend/public/deployments/local.json /app/backend/.env.web3

mkdir -p /var/run/mysqld /var/log/supervisor
chown -R mysql:mysql /var/run/mysqld /var/lib/mysql

exec supervisord -n -c /app/docker/supervisord.conf
