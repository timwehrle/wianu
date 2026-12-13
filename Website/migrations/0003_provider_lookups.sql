CREATE TABLE "provider_lookups" (
	"provider" text NOT NULL,
	"media_type" text NOT NULL,
	"tmdb_id" integer NOT NULL,
	"requests" bigint DEFAULT 1 NOT NULL,
	"misses" bigint NOT NULL,
	"last_seen" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "provider_lookups_provider_media_type_tmdb_id_pk" PRIMARY KEY("provider","media_type","tmdb_id"),
	CONSTRAINT "provider_lookups_type_check" CHECK ("provider_lookups"."media_type" IN ('movie', 'tv')),
	CONSTRAINT "provider_lookups_id_check" CHECK ("provider_lookups"."tmdb_id" > 0),
	CONSTRAINT "provider_lookups_counts_check" CHECK ("provider_lookups"."misses" BETWEEN 0 AND "provider_lookups"."requests")
);
--> statement-breakpoint
CREATE INDEX "provider_lookups_recent_idx" ON "provider_lookups" USING btree ("last_seen" DESC NULLS LAST);
--> statement-breakpoint
GRANT SELECT, INSERT, DELETE, UPDATE (requests, misses, last_seen)
    ON provider_lookups TO wianu_app;
