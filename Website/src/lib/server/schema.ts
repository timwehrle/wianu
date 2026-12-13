import { sql } from 'drizzle-orm';
import {
	bigint,
	check,
	customType,
	index,
	integer,
	pgTable,
	pgView,
	primaryKey,
	text,
	timestamp
} from 'drizzle-orm/pg-core';

// Letterboxd short codes are case-sensitive even on databases with other collations.
const externalId = customType<{ data: string }>({
	dataType: () => 'text COLLATE "C"'
});

export const mediaIdentifiers = pgTable(
	'media_identifiers',
	{
		provider: text('provider').notNull(),
		externalId: externalId('external_id').notNull(),
		tmdbId: integer('tmdb_id').notNull(),
		mediaType: text('media_type', { enum: ['movie', 'tv'] }).notNull(),
		source: text('source').notNull(),
		createdAt: timestamp('created_at', { withTimezone: true })
			.defaultNow()
			.notNull(),
		updatedAt: timestamp('updated_at', { withTimezone: true })
			.defaultNow()
			.notNull()
	},
	(table) => [
		primaryKey({
			name: 'media_identifiers_pkey',
			columns: [table.provider, table.externalId]
		}),
		index('media_identifiers_tmdb_idx').on(table.mediaType, table.tmdbId),
		check(
			'media_identifiers_provider_check',
			sql`${table.provider} ~ '^[a-z][a-z0-9_]{0,31}$'`
		),
		check(
			'media_identifiers_external_id_check',
			sql`length(${table.externalId}) BETWEEN 1 AND 128`
		),
		check('media_identifiers_tmdb_id_check', sql`${table.tmdbId} > 0`),
		check(
			'media_identifiers_media_type_check',
			sql`${table.mediaType} IN ('movie', 'tv')`
		),
		check('media_identifiers_source_check', sql`btrim(${table.source}) <> ''`)
	]
);

export const identifierMisses = pgTable(
	'identifier_misses',
	{
		provider: text('provider').notNull(),
		externalId: externalId('external_id').notNull(),
		lastSeen: timestamp('last_seen', { withTimezone: true })
			.defaultNow()
			.notNull(),
		requests: bigint('requests', { mode: 'number' }).default(1).notNull()
	},
	(table) => [
		primaryKey({ columns: [table.provider, table.externalId] }),
		index('identifier_misses_recent_idx').on(
			table.lastSeen.desc(),
			table.externalId
		),
		check(
			'identifier_misses_provider_check',
			sql`${table.provider} = 'letterboxd'`
		),
		check(
			'identifier_misses_external_id_check',
			sql`${table.externalId} ~ '^[A-Za-z0-9]{1,128}$'`
		),
		check('identifier_misses_requests_check', sql`${table.requests} > 0`)
	]
);

export const unresolvedIdentifiers = pgView('unresolved_identifiers').as((qb) =>
	qb
		.select({
			provider: identifierMisses.provider,
			externalId: identifierMisses.externalId,
			requests: identifierMisses.requests
		})
		.from(identifierMisses).where(sql`NOT EXISTS (
		SELECT FROM ${mediaIdentifiers}
		WHERE ${mediaIdentifiers.provider} = ${identifierMisses.provider}
		  AND ${mediaIdentifiers.externalId} = ${identifierMisses.externalId}
	)`)
);

export const providerLookups = pgTable(
	'provider_lookups',
	{
		provider: text('provider').notNull(),
		mediaType: text('media_type', { enum: ['movie', 'tv'] }).notNull(),
		tmdbId: integer('tmdb_id').notNull(),
		requests: bigint('requests', { mode: 'number' }).default(1).notNull(),
		misses: bigint('misses', { mode: 'number' }).notNull(),
		lastSeen: timestamp('last_seen', { withTimezone: true })
			.defaultNow()
			.notNull()
	},
	(table) => [
		primaryKey({ columns: [table.provider, table.mediaType, table.tmdbId] }),
		index('provider_lookups_recent_idx').on(table.lastSeen.desc()),
		check(
			'provider_lookups_type_check',
			sql`${table.mediaType} IN ('movie', 'tv')`
		),
		check('provider_lookups_id_check', sql`${table.tmdbId} > 0`),
		check(
			'provider_lookups_counts_check',
			sql`${table.misses} BETWEEN 0 AND ${table.requests}`
		)
	]
);
