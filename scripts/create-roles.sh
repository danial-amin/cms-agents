#!/usr/bin/env bash
# =============================================================================
# create-roles.sh — Create custom Directus roles for voice agent management
# =============================================================================
# Usage:  ./scripts/create-roles.sh
#
# Creates these roles:
#   - Agent Manager  — full CRUD on agent collections, read-only on logs
#   - Content Editor — manage prompts and knowledge bases
#   - Analyst        — read-only access to logs and agents
# =============================================================================

set -euo pipefail
cd "$(dirname "$0")/.."

source .env

BASE_URL="http://localhost:${DIRECTUS_PORT:-8055}"

log()  { printf "\033[1;34m[roles]\033[0m %s\n" "$*"; }
err()  { printf "\033[1;31m[error]\033[0m %s\n" "$*" >&2; exit 1; }

# --- Authenticate ------------------------------------------------------------
log "Authenticating ..."
AUTH_RESPONSE=$(curl -sf -X POST "${BASE_URL}/auth/login" \
  -H "Content-Type: application/json" \
  -d "{\"email\":\"${ADMIN_EMAIL}\",\"password\":\"${ADMIN_PASSWORD}\"}")

TOKEN=$(echo "$AUTH_RESPONSE" | jq -r '.data.access_token')
[ -z "$TOKEN" ] || [ "$TOKEN" = "null" ] && err "Authentication failed."

AUTH="Authorization: Bearer ${TOKEN}"

# --- Helper -------------------------------------------------------------------
create_role() {
  local name="$1"
  local description="$2"
  local icon="$3"
  local result
  result=$(curl -sf -X POST "${BASE_URL}/roles" \
    -H "Content-Type: application/json" \
    -H "${AUTH}" \
    -d "{\"name\":\"${name}\",\"description\":\"${description}\",\"icon\":\"${icon}\",\"admin_access\":false,\"app_access\":true}")
  echo "$result" | jq -r '.data.id'
}

create_permission() {
  local role_id="$1"
  local collection="$2"
  local action="$3"
  curl -sf -X POST "${BASE_URL}/permissions" \
    -H "Content-Type: application/json" \
    -H "${AUTH}" \
    -d "{\"role\":\"${role_id}\",\"collection\":\"${collection}\",\"action\":\"${action}\",\"fields\":[\"*\"]}" > /dev/null
}

# --- Create Roles -------------------------------------------------------------
log "Creating Agent Manager role ..."
MANAGER_ID=$(create_role "Agent Manager" "Full management of voice agents and channels" "engineering")
for collection in voice_agents agent_channels api_keys prompt_templates knowledge_bases; do
  for action in create read update delete; do
    create_permission "$MANAGER_ID" "$collection" "$action"
  done
done
# Read-only on logs
create_permission "$MANAGER_ID" "conversation_logs" "read"
log "  Agent Manager created (${MANAGER_ID})"

log "Creating Content Editor role ..."
EDITOR_ID=$(create_role "Content Editor" "Manage prompts, knowledge bases, and view agents" "edit_note")
for collection in prompt_templates knowledge_bases; do
  for action in create read update delete; do
    create_permission "$EDITOR_ID" "$collection" "$action"
  done
done
create_permission "$EDITOR_ID" "voice_agents" "read"
log "  Content Editor created (${EDITOR_ID})"

log "Creating Analyst role ..."
ANALYST_ID=$(create_role "Analyst" "Read-only access to agents, logs, and analytics" "analytics")
for collection in voice_agents agent_channels conversation_logs prompt_templates knowledge_bases; do
  create_permission "$ANALYST_ID" "$collection" "read"
done
log "  Analyst created (${ANALYST_ID})"

log ""
log "Roles created successfully!"
log "  Agent Manager: ${MANAGER_ID}"
log "  Content Editor: ${EDITOR_ID}"
log "  Analyst: ${ANALYST_ID}"
log ""
log "Assign users to roles in the Directus Admin Panel → Settings → Roles."
