#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh — First-time setup for CMS Agents
# =============================================================================
# Usage:  ./scripts/bootstrap.sh
#
# This script:
#   1. Copies .env.example → .env (if .env doesn't exist)
#   2. Generates secure random secrets for keys and passwords
#   3. Starts the Docker containers
#   4. Waits for Directus to become healthy
#   5. Applies the schema snapshot
# =============================================================================

set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT_ROOT="$(pwd)"

# --- Helpers -----------------------------------------------------------------
log()  { printf "\033[1;34m[bootstrap]\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m[warning]\033[0m %s\n" "$*"; }
err()  { printf "\033[1;31m[error]\033[0m %s\n" "$*" >&2; exit 1; }

generate_secret() {
  openssl rand -hex 32 2>/dev/null || head -c 64 /dev/urandom | base64 | tr -dc 'a-zA-Z0-9' | head -c 64
}

# --- Step 1: Environment file -----------------------------------------------
if [ ! -f "$PROJECT_ROOT/.env" ]; then
  log "Creating .env from .env.example ..."
  cp "$PROJECT_ROOT/.env.example" "$PROJECT_ROOT/.env"

  # Generate secure values
  DIRECTUS_KEY=$(generate_secret)
  DIRECTUS_SECRET=$(generate_secret)
  DB_PASSWORD=$(generate_secret)
  REDIS_PASSWORD=$(generate_secret)
  ADMIN_PASSWORD=$(openssl rand -base64 16 2>/dev/null || generate_secret | head -c 16)

  # Replace placeholders
  if [[ "$OSTYPE" == "darwin"* ]]; then
    SED_INPLACE="sed -i ''"
  else
    SED_INPLACE="sed -i"
  fi

  $SED_INPLACE "s|DIRECTUS_KEY=.*|DIRECTUS_KEY=${DIRECTUS_KEY}|" "$PROJECT_ROOT/.env"
  $SED_INPLACE "s|DIRECTUS_SECRET=.*|DIRECTUS_SECRET=${DIRECTUS_KEY}|" "$PROJECT_ROOT/.env"
  $SED_INPLACE "s|DB_PASSWORD=.*|DB_PASSWORD=${DB_PASSWORD}|" "$PROJECT_ROOT/.env"
  $SED_INPLACE "s|REDIS_PASSWORD=.*|REDIS_PASSWORD=${REDIS_PASSWORD}|" "$PROJECT_ROOT/.env"
  $SED_INPLACE "s|ADMIN_PASSWORD=.*|ADMIN_PASSWORD=${ADMIN_PASSWORD}|" "$PROJECT_ROOT/.env"

  log "Generated secure secrets in .env"
  log "Admin password: ${ADMIN_PASSWORD}"
  log "IMPORTANT: Save this password — it will not be shown again."
else
  log ".env already exists, skipping generation."
fi

# --- Step 2: Start containers -----------------------------------------------
log "Starting Docker containers ..."
docker compose up -d

# --- Step 3: Wait for Directus ----------------------------------------------
log "Waiting for Directus to become healthy ..."
RETRIES=30
until curl -sf http://localhost:${DIRECTUS_PORT:-8055}/server/health > /dev/null 2>&1; do
  RETRIES=$((RETRIES - 1))
  if [ "$RETRIES" -le 0 ]; then
    err "Directus did not become healthy. Check 'docker compose logs directus'."
  fi
  sleep 2
done
log "Directus is healthy."

# --- Step 4: Apply schema snapshot -------------------------------------------
if [ -f "$PROJECT_ROOT/snapshots/voice-agents-schema.yaml" ]; then
  log "Applying schema snapshot ..."
  docker compose exec directus npx directus schema apply --yes /directus/snapshots/voice-agents-schema.yaml || {
    warn "Schema apply failed — you may need to apply it manually after first login."
  }
  log "Schema applied."
else
  warn "No schema snapshot found at snapshots/voice-agents-schema.yaml"
fi

log "Bootstrap complete!"
log ""
log "  Directus Admin:  http://localhost:${DIRECTUS_PORT:-8055}"
log "  Admin Email:     ${ADMIN_EMAIL:-admin@example.com}"
log ""
