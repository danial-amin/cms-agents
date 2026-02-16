/**
 * Voice Agents — Custom Directus Endpoint Extension
 *
 * Provides additional REST endpoints beyond the standard Directus CRUD:
 *
 *   GET  /voice-agents/health          - Health check for external monitors
 *   GET  /voice-agents/:slug/config    - Public agent config for voice platform
 *   POST /voice-agents/:slug/converse  - Start or continue a conversation
 *   POST /voice-agents/webhook/call    - Inbound telephony webhook handler
 */

export default (router, context) => {
	const { services, getSchema } = context;
	const { ItemsService } = services;

	// -------------------------------------------------------------------------
	// GET /voice-agents/health
	// -------------------------------------------------------------------------
	router.get('/health', (_req, res) => {
		res.json({
			status: 'ok',
			service: 'voice-agents',
			timestamp: new Date().toISOString(),
		});
	});

	// -------------------------------------------------------------------------
	// GET /voice-agents/:slug/config
	// Returns the public-facing configuration for a voice agent.
	// Used by telephony/chat integrations to initialise a session.
	// -------------------------------------------------------------------------
	router.get('/:slug/config', async (req, res) => {
		try {
			const schema = await getSchema();
			const agentsService = new ItemsService('voice_agents', {
				schema,
				accountability: req.accountability,
			});

			const agents = await agentsService.readByQuery({
				filter: {
					slug: { _eq: req.params.slug },
					status: { _eq: 'active' },
				},
				fields: [
					'id',
					'name',
					'slug',
					'language',
					'voice_provider',
					'voice_id',
					'llm_provider',
					'llm_model',
					'agent_config',
					'prompts.id',
					'prompts.type',
					'prompts.content',
					'prompts.variables',
					'channels.id',
					'channels.channel_type',
					'channels.channel_config',
				],
				limit: 1,
			});

			if (!agents.length) {
				return res.status(404).json({
					errors: [{ message: `Agent '${req.params.slug}' not found or not active.` }],
				});
			}

			return res.json({ data: agents[0] });
		} catch (error) {
			return res.status(500).json({
				errors: [{ message: error.message }],
			});
		}
	});

	// -------------------------------------------------------------------------
	// POST /voice-agents/:slug/converse
	// Accepts a conversation turn and returns the agent's response.
	//
	// Body: {
	//   session_id: string,
	//   message: string,
	//   caller_id?: string,
	//   channel?: string,
	//   metadata?: object
	// }
	// -------------------------------------------------------------------------
	router.post('/:slug/converse', async (req, res) => {
		try {
			const { session_id, message, caller_id, channel, metadata } = req.body;

			if (!session_id || !message) {
				return res.status(400).json({
					errors: [{ message: 'session_id and message are required.' }],
				});
			}

			const schema = await getSchema();
			const agentsService = new ItemsService('voice_agents', {
				schema,
				accountability: req.accountability,
			});

			const agents = await agentsService.readByQuery({
				filter: {
					slug: { _eq: req.params.slug },
					status: { _eq: 'active' },
				},
				fields: ['id', 'llm_provider', 'llm_model', 'agent_config'],
				limit: 1,
			});

			if (!agents.length) {
				return res.status(404).json({
					errors: [{ message: `Agent '${req.params.slug}' not found or not active.` }],
				});
			}

			const agent = agents[0];

			// ------------------------------------------------------------------
			// TODO: Implement actual LLM call here.
			// This is a placeholder that returns a stub response.
			// In production, this would:
			//   1. Retrieve/create conversation log entry
			//   2. Build prompt from templates + conversation history
			//   3. Call the configured LLM provider
			//   4. Return the response and update the conversation log
			// ------------------------------------------------------------------

			const response = {
				session_id,
				agent_id: agent.id,
				reply: `[Placeholder] Agent received: "${message}". LLM integration pending.`,
				metadata: {
					llm_provider: agent.llm_provider,
					llm_model: agent.llm_model,
					timestamp: new Date().toISOString(),
				},
			};

			return res.json({ data: response });
		} catch (error) {
			return res.status(500).json({
				errors: [{ message: error.message }],
			});
		}
	});

	// -------------------------------------------------------------------------
	// POST /voice-agents/webhook/call
	// Generic inbound webhook for telephony providers (Twilio, Vonage, etc.)
	//
	// Body varies by provider. This endpoint normalises the payload and
	// routes it to the appropriate agent.
	// -------------------------------------------------------------------------
	router.post('/webhook/call', async (req, res) => {
		try {
			const payload = req.body;

			// ------------------------------------------------------------------
			// TODO: Implement provider-specific parsing.
			// Detect provider from headers/payload, normalise to a common format,
			// look up the agent by phone number, and initiate a conversation.
			// ------------------------------------------------------------------

			const schema = await getSchema();
			const logsService = new ItemsService('conversation_logs', {
				schema,
				accountability: { admin: true },
			});

			const logEntry = await logsService.createOne({
				session_id: payload.CallSid || payload.conversation_uuid || `session-${Date.now()}`,
				caller_id: payload.From || payload.from || 'unknown',
				direction: 'inbound',
				status: 'in_progress',
				started_at: new Date().toISOString(),
				transcript: [],
				metadata: { raw_webhook: payload },
			});

			return res.json({
				data: {
					log_id: logEntry,
					status: 'received',
					message: 'Webhook received. Conversation session created.',
				},
			});
		} catch (error) {
			return res.status(500).json({
				errors: [{ message: error.message }],
			});
		}
	});
};
