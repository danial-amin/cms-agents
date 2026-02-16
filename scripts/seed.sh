#!/usr/bin/env bash
# =============================================================================
# seed.sh — Seed sample data into the CMS via the Directus API
# =============================================================================
# Usage:  ./scripts/seed.sh
#
# Requires:
#   - Directus running (docker compose up)
#   - .env file with ADMIN_EMAIL and ADMIN_PASSWORD
#   - jq installed
# =============================================================================

set -euo pipefail
cd "$(dirname "$0")/.."

source .env

BASE_URL="http://localhost:${DIRECTUS_PORT:-8055}"

log()  { printf "\033[1;34m[seed]\033[0m %s\n" "$*"; }
err()  { printf "\033[1;31m[error]\033[0m %s\n" "$*" >&2; exit 1; }

# --- Authenticate ------------------------------------------------------------
log "Authenticating as ${ADMIN_EMAIL} ..."
AUTH_RESPONSE=$(curl -sf -X POST "${BASE_URL}/auth/login" \
  -H "Content-Type: application/json" \
  -d "{\"email\":\"${ADMIN_EMAIL}\",\"password\":\"${ADMIN_PASSWORD}\"}")

TOKEN=$(echo "$AUTH_RESPONSE" | jq -r '.data.access_token')
if [ -z "$TOKEN" ] || [ "$TOKEN" = "null" ]; then
  err "Authentication failed. Is Directus running? Are credentials correct?"
fi
log "Authenticated."

AUTH_HEADER="Authorization: Bearer ${TOKEN}"

# --- Helper: POST item -------------------------------------------------------
create_item() {
  local collection="$1"
  local data="$2"
  local result
  result=$(curl -sf -X POST "${BASE_URL}/items/${collection}" \
    -H "Content-Type: application/json" \
    -H "${AUTH_HEADER}" \
    -d "${data}")
  echo "$result" | jq -r '.data.id'
}

# --- Seed Voice Agents -------------------------------------------------------
log "Creating sample voice agents ..."

AGENT_1_ID=$(create_item "voice_agents" '{
  "name": "Customer Support Agent",
  "slug": "customer-support-en",
  "description": "Handles inbound customer support calls in English. Trained on product FAQ and return policies.",
  "language": "en",
  "status": "active",
  "voice_provider": "elevenlabs",
  "voice_id": "21m00Tcm4TlvDq8ikWAM",
  "llm_provider": "openai",
  "llm_model": "gpt-4o",
  "agent_config": {
    "temperature": 0.7,
    "max_tokens": 500,
    "system_prompt_type": "system",
    "enable_interruption": true,
    "silence_timeout_ms": 3000
  }
}')
log "  Created agent: Customer Support Agent (${AGENT_1_ID})"

AGENT_2_ID=$(create_item "voice_agents" '{
  "name": "Appointment Scheduler",
  "slug": "appointment-scheduler-en",
  "description": "Books and manages appointments via phone. Integrates with calendar systems.",
  "language": "en",
  "status": "active",
  "voice_provider": "openai_tts",
  "voice_id": "alloy",
  "llm_provider": "anthropic",
  "llm_model": "claude-sonnet-4-20250514",
  "agent_config": {
    "temperature": 0.5,
    "max_tokens": 400,
    "enable_interruption": true,
    "silence_timeout_ms": 5000
  }
}')
log "  Created agent: Appointment Scheduler (${AGENT_2_ID})"

AGENT_3_ID=$(create_item "voice_agents" '{
  "name": "Soporte al Cliente",
  "slug": "customer-support-es",
  "description": "Agente de soporte al cliente en español.",
  "language": "es",
  "status": "draft",
  "voice_provider": "google_tts",
  "voice_id": "es-US-Standard-A",
  "llm_provider": "openai",
  "llm_model": "gpt-4o",
  "agent_config": {
    "temperature": 0.7,
    "max_tokens": 500
  }
}')
log "  Created agent: Soporte al Cliente (${AGENT_3_ID})"

# --- Seed Prompt Templates ----------------------------------------------------
log "Creating prompt templates ..."

create_item "prompt_templates" "{
  \"name\": \"Customer Support System Prompt\",
  \"type\": \"system\",
  \"status\": \"published\",
  \"agent_id\": \"${AGENT_1_ID}\",
  \"content\": \"You are a friendly and professional customer support agent for {{company_name}}. Your goal is to help callers with product questions, order status, and returns. Always verify the caller's identity before accessing account information. Be concise — callers prefer quick answers. If you cannot resolve the issue, offer to escalate to a human agent.\",
  \"variables\": [\"company_name\"]
}"

create_item "prompt_templates" "{
  \"name\": \"Customer Support Greeting\",
  \"type\": \"greeting\",
  \"status\": \"published\",
  \"agent_id\": \"${AGENT_1_ID}\",
  \"content\": \"Hello! Thank you for calling {{company_name}} support. My name is {{agent_name}}. How can I help you today?\",
  \"variables\": [\"company_name\", \"agent_name\"]
}"

create_item "prompt_templates" "{
  \"name\": \"Appointment Scheduler System Prompt\",
  \"type\": \"system\",
  \"status\": \"published\",
  \"agent_id\": \"${AGENT_2_ID}\",
  \"content\": \"You are an appointment scheduling assistant for {{business_name}}. Help callers book, reschedule, or cancel appointments. Available hours are {{available_hours}}. Always confirm the date, time, and service type before finalising. If no slots are available, offer the nearest alternative.\",
  \"variables\": [\"business_name\", \"available_hours\"]
}"

log "  Created 3 prompt templates."

# --- Seed Channels ------------------------------------------------------------
log "Creating agent channels ..."

create_item "agent_channels" "{
  \"agent_id\": \"${AGENT_1_ID}\",
  \"channel_type\": \"phone_twilio\",
  \"status\": \"active\",
  \"channel_config\": {
    \"phone_number\": \"+15551234567\",
    \"webhook_url\": \"https://api.example.com/webhooks/twilio/inbound\",
    \"status_callback_url\": \"https://api.example.com/webhooks/twilio/status\"
  }
}"

create_item "agent_channels" "{
  \"agent_id\": \"${AGENT_1_ID}\",
  \"channel_type\": \"webchat\",
  \"status\": \"active\",
  \"channel_config\": {
    \"widget_id\": \"cs-widget-001\",
    \"allowed_origins\": [\"https://www.example.com\", \"https://support.example.com\"]
  }
}"

create_item "agent_channels" "{
  \"agent_id\": \"${AGENT_2_ID}\",
  \"channel_type\": \"phone_twilio\",
  \"status\": \"active\",
  \"channel_config\": {
    \"phone_number\": \"+15559876543\",
    \"webhook_url\": \"https://api.example.com/webhooks/twilio/appointments\"
  }
}"

log "  Created 3 channels."

# --- Seed Knowledge Base ------------------------------------------------------
log "Creating knowledge base articles ..."

create_item "knowledge_bases" "{
  \"title\": \"Return Policy\",
  \"status\": \"published\",
  \"category\": \"Policies\",
  \"agent_id\": \"${AGENT_1_ID}\",
  \"content\": \"## Return Policy\n\nCustomers may return items within 30 days of purchase for a full refund.\n\n### Conditions\n- Item must be in original packaging\n- Receipt or order number required\n- Sale items are final sale\n\n### Process\n1. Customer provides order number\n2. Agent verifies purchase date\n3. If eligible, generate return label\n4. Refund processed within 5-7 business days after item received\",
  \"tags\": [\"returns\", \"refunds\", \"policy\"]
}"

create_item "knowledge_bases" "{
  \"title\": \"Appointment Types and Duration\",
  \"status\": \"published\",
  \"category\": \"Services\",
  \"agent_id\": \"${AGENT_2_ID}\",
  \"content\": \"## Available Appointment Types\n\n| Service | Duration | Price |\n|---------|----------|-------|\n| Consultation | 30 min | Free |\n| Standard Visit | 60 min | \$100 |\n| Extended Session | 90 min | \$150 |\n\n### Booking Rules\n- Minimum 24h advance booking\n- Cancellations require 12h notice\n- No-shows may incur a \$25 fee\",
  \"tags\": [\"appointments\", \"services\", \"pricing\"]
}"

log "  Created 2 knowledge base articles."

log ""
log "Seeding complete! Visit ${BASE_URL} to view the data."
