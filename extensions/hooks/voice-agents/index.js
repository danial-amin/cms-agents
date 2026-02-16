/**
 * Voice Agents — Custom Directus Hook Extension
 *
 * Lifecycle hooks for voice agent collections:
 *
 *   - voice_agents.items.create  → Validate config, log creation
 *   - voice_agents.items.update  → Invalidate caches when agent changes
 *   - conversation_logs.items.create → Auto-set timestamps
 *   - conversation_logs.items.update → Calculate duration on completion
 */

export default ({ action, filter }, context) => {
	const { services, logger } = context;

	// -------------------------------------------------------------------------
	// Filter: Validate voice agent before creation
	// -------------------------------------------------------------------------
	filter('voice_agents.items.create', (payload) => {
		if (!payload.name || !payload.slug) {
			throw new Error('Voice agent requires both name and slug.');
		}

		// Normalise slug to lowercase kebab-case
		payload.slug = payload.slug
			.toLowerCase()
			.replace(/[^a-z0-9-]/g, '-')
			.replace(/-+/g, '-')
			.replace(/^-|-$/g, '');

		return payload;
	});

	// -------------------------------------------------------------------------
	// Action: Log when a new voice agent is created
	// -------------------------------------------------------------------------
	action('voice_agents.items.create', ({ key, payload }) => {
		logger.info(`Voice agent created: ${payload.name} (${key})`);
	});

	// -------------------------------------------------------------------------
	// Action: Log when a voice agent is updated
	// -------------------------------------------------------------------------
	action('voice_agents.items.update', ({ keys, payload }) => {
		const changes = Object.keys(payload).join(', ');
		logger.info(`Voice agent(s) updated: [${keys.join(', ')}] — fields: ${changes}`);

		// TODO: Invalidate any external caches (CDN, Redis keys, etc.)
		// when agent configuration changes. This is where you'd call
		// an external cache purge API if needed.
	});

	// -------------------------------------------------------------------------
	// Action: Auto-compute duration when a conversation is completed
	// -------------------------------------------------------------------------
	action('conversation_logs.items.update', async ({ keys, payload }, { database, schema }) => {
		if (!payload.status || !['completed', 'escalated', 'failed'].includes(payload.status)) {
			return;
		}

		if (payload.ended_at) {
			return; // Already set — don't overwrite
		}

		const { ItemsService } = services;
		const logsService = new ItemsService('conversation_logs', {
			schema,
			knex: database,
			accountability: { admin: true },
		});

		for (const key of keys) {
			try {
				const log = await logsService.readOne(key, { fields: ['started_at'] });

				if (log.started_at) {
					const started = new Date(log.started_at);
					const ended = new Date();
					const durationSeconds = Math.round((ended - started) / 1000);

					await logsService.updateOne(key, {
						ended_at: ended.toISOString(),
						duration_seconds: durationSeconds,
					});

					logger.info(`Conversation ${key} completed — duration: ${durationSeconds}s`);
				}
			} catch (err) {
				logger.error(`Failed to update conversation duration for ${key}: ${err.message}`);
			}
		}
	});

	// -------------------------------------------------------------------------
	// Filter: Prevent deletion of active agents with live channels
	// -------------------------------------------------------------------------
	filter('voice_agents.items.delete', async (keys, _meta, { database, schema }) => {
		const { ItemsService } = services;
		const channelsService = new ItemsService('agent_channels', {
			schema,
			knex: database,
			accountability: { admin: true },
		});

		for (const key of keys) {
			const activeChannels = await channelsService.readByQuery({
				filter: {
					agent_id: { _eq: key },
					status: { _eq: 'active' },
				},
				limit: 1,
			});

			if (activeChannels.length > 0) {
				throw new Error(
					`Cannot delete agent ${key}: it has active channels. Deactivate channels first.`
				);
			}
		}

		return keys;
	});
};
