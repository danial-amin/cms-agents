# CMS Agents — Directus Voice Agent Management

A Directus-based CMS for managing voice agents, their configurations, prompt templates, knowledge bases, and conversation logs. Designed to serve as the central back-office for teams building and operating voice AI agents across multiple channels (phone, webchat, API).

## Architecture

```
┌─────────────────────────────────────────────────────┐
│                   Directus CMS                      │
│  ┌─────────────┐  ┌──────────┐  ┌───────────────┐  │
│  │ Admin Panel  │  │ REST API │  │  Extensions   │  │
│  │   (UI)       │  │ /items/* │  │  /voice-agents│  │
│  └──────┬───────┘  └────┬─────┘  └───────┬───────┘  │
│         └───────────────┼────────────────┘          │
│                    ┌────┴────┐                       │
│                    │ Postgres│                       │
│                    └────┬────┘                       │
│                    ┌────┴────┐                       │
│                    │  Redis  │ (cache + rate limit)  │
│                    └─────────┘                       │
└─────────────────────────────────────────────────────┘
         │                           │
    Telephony                   Chat / API
   (Twilio, Vonage)           (Web, Mobile)
```

## Data Model

| Collection | Purpose |
|---|---|
| `voice_agents` | Central registry of all voice agents with LLM and TTS configuration |
| `prompt_templates` | System prompts, greetings, fallbacks, and escalation templates |
| `agent_channels` | Deployment channels per agent (phone, webchat, REST API, WebSocket) |
| `conversation_logs` | Full conversation transcripts with metadata and summaries |
| `knowledge_bases` | Reference articles and FAQs that agents can use during conversations |
| `api_keys` | Credentials for third-party providers (LLM, TTS, telephony) |

## Prerequisites

- [Docker](https://docs.docker.com/get-docker/) and [Docker Compose](https://docs.docker.com/compose/install/)
- `curl` and `jq` (for running seed scripts)

## Quick Start

### 1. Bootstrap the project

```bash
./scripts/bootstrap.sh
```

This will:
- Generate a `.env` file with secure random secrets
- Start PostgreSQL, Redis, and Directus containers
- Wait for Directus to become healthy
- Apply the schema snapshot to create all collections

### 2. Access the admin panel

Open **http://localhost:8055** and log in with the credentials printed by the bootstrap script.

### 3. (Optional) Seed sample data

```bash
./scripts/seed.sh
```

Creates sample voice agents, prompt templates, channels, and knowledge base articles.

### 4. (Optional) Create roles and permissions

```bash
./scripts/create-roles.sh
```

Creates three roles:
- **Agent Manager** — full CRUD on agents, channels, keys, prompts, knowledge; read-only on logs
- **Content Editor** — manage prompts and knowledge bases; read-only on agents
- **Analyst** — read-only access to all collections

## Manual Setup

If you prefer to configure things yourself:

```bash
# 1. Copy and edit the environment file
cp .env.example .env
# Edit .env with your preferred values

# 2. Start containers
docker compose up -d

# 3. Apply schema (after Directus is healthy)
docker compose exec directus npx directus schema apply /directus/snapshots/voice-agents-schema.yaml
```

## Project Structure

```
cms-agents/
├── docker-compose.yml              # Directus + PostgreSQL + Redis
├── .env.example                    # Environment variable template
├── snapshots/
│   └── voice-agents-schema.yaml    # Directus schema snapshot (data model)
├── extensions/
│   ├── endpoints/
│   │   └── voice-agents/
│   │       └── index.js            # Custom REST endpoints
│   └── hooks/
│       └── voice-agents/
│           └── index.js            # Lifecycle hooks (validation, logging)
├── scripts/
│   ├── bootstrap.sh                # First-time project setup
│   ├── seed.sh                     # Sample data seeder
│   └── create-roles.sh             # Role and permission setup
└── uploads/                        # File upload storage
```

## Custom API Endpoints

The `extensions/endpoints/voice-agents/` extension adds these endpoints:

| Method | Path | Description |
|---|---|---|
| `GET` | `/voice-agents/health` | Health check |
| `GET` | `/voice-agents/:slug/config` | Get agent config by slug (for platform integration) |
| `POST` | `/voice-agents/:slug/converse` | Send a message to an agent and get a response |
| `POST` | `/voice-agents/webhook/call` | Inbound telephony webhook handler |

### Example: Get agent config

```bash
curl http://localhost:8055/voice-agents/customer-support-en/config \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### Example: Send a message

```bash
curl -X POST http://localhost:8055/voice-agents/customer-support-en/converse \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -d '{
    "session_id": "call-12345",
    "message": "I want to return an item",
    "caller_id": "+15551234567"
  }'
```

## Lifecycle Hooks

The `extensions/hooks/voice-agents/` extension provides:

- **Slug normalisation** — auto-converts agent slugs to lowercase kebab-case on creation
- **Deletion guard** — prevents deleting agents that have active channels
- **Duration calculation** — auto-computes conversation duration when a log is marked as completed/escalated/failed
- **Audit logging** — logs agent creation and update events

## Common Operations

```bash
# Start all services
docker compose up -d

# Stop all services
docker compose down

# View Directus logs
docker compose logs -f directus

# Export current schema (after making changes in the admin UI)
docker compose exec directus npx directus schema snapshot /directus/snapshots/voice-agents-schema.yaml

# Apply schema changes
docker compose exec directus npx directus schema apply /directus/snapshots/voice-agents-schema.yaml

# Access PostgreSQL directly
docker compose exec postgres psql -U directus -d cms_agents
```

## Environment Variables

See [`.env.example`](.env.example) for the full list. Key variables:

| Variable | Description | Default |
|---|---|---|
| `DIRECTUS_PORT` | Port for the Directus admin panel and API | `8055` |
| `ADMIN_EMAIL` | Admin account email | `admin@example.com` |
| `ADMIN_PASSWORD` | Admin account password | _(generated)_ |
| `DB_DATABASE` | PostgreSQL database name | `cms_agents` |
| `CORS_ORIGIN` | Allowed CORS origins | `*` |
| `CACHE_TTL` | Redis cache TTL | `5m` |
