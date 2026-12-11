CREATE TABLE "identifier_misses" (
	"provider" text NOT NULL,
	"external_id" text COLLATE "C" NOT NULL,
	"requests" bigint DEFAULT 1 NOT NULL,
	CONSTRAINT "identifier_misses_provider_external_id_pk" PRIMARY KEY("provider","external_id"),
	CONSTRAINT "identifier_misses_provider_check" CHECK ("identifier_misses"."provider" = 'letterboxd'),
	CONSTRAINT "identifier_misses_external_id_check" CHECK ("identifier_misses"."external_id" ~ '^[A-Za-z0-9]{1,128}$'),
	CONSTRAINT "identifier_misses_requests_check" CHECK ("identifier_misses"."requests" > 0)
);
--> statement-breakpoint
CREATE TABLE "media_identifiers" (
	"provider" text NOT NULL,
	"external_id" text COLLATE "C" NOT NULL,
	"tmdb_id" integer NOT NULL,
	"media_type" text NOT NULL,
	"source" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "media_identifiers_pkey" PRIMARY KEY("provider","external_id"),
	CONSTRAINT "media_identifiers_provider_check" CHECK ("media_identifiers"."provider" ~ '^[a-z][a-z0-9_]{0,31}$'),
	CONSTRAINT "media_identifiers_external_id_check" CHECK (length("media_identifiers"."external_id") BETWEEN 1 AND 128),
	CONSTRAINT "media_identifiers_tmdb_id_check" CHECK ("media_identifiers"."tmdb_id" > 0),
	CONSTRAINT "media_identifiers_media_type_check" CHECK ("media_identifiers"."media_type" IN ('movie', 'tv')),
	CONSTRAINT "media_identifiers_source_check" CHECK (btrim("media_identifiers"."source") <> '')
);
--> statement-breakpoint
CREATE INDEX "media_identifiers_tmdb_idx" ON "media_identifiers" USING btree ("media_type","tmdb_id");
--> statement-breakpoint
CREATE VIEW "unresolved_identifiers" AS (select "provider", "external_id", "requests" from "identifier_misses" where NOT EXISTS (
		SELECT FROM "media_identifiers"
		WHERE "media_identifiers"."provider" = "identifier_misses"."provider"
		  AND "media_identifiers"."external_id" = "identifier_misses"."external_id"
	));
--> statement-breakpoint
DO $$
BEGIN
    IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'wianu_lookup') THEN
        GRANT SELECT ON media_identifiers TO wianu_lookup;
        GRANT SELECT, INSERT (provider, external_id, requests), UPDATE (requests)
            ON identifier_misses TO wianu_lookup;
    END IF;
END $$;
