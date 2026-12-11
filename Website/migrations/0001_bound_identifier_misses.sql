ALTER TABLE "identifier_misses" ADD COLUMN "last_seen" timestamp with time zone DEFAULT now() NOT NULL;--> statement-breakpoint
CREATE INDEX "identifier_misses_recent_idx" ON "identifier_misses" USING btree ("last_seen" DESC NULLS LAST,"external_id");
--> statement-breakpoint
DELETE FROM identifier_misses WHERE (provider, external_id) IN (
    SELECT provider, external_id FROM identifier_misses
    ORDER BY last_seen DESC NULLS LAST, external_id OFFSET 10000
);
--> statement-breakpoint
DO $$
BEGIN
    IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'wianu_lookup') THEN
        GRANT DELETE, INSERT (last_seen), UPDATE (last_seen) ON identifier_misses TO wianu_lookup;
    END IF;
END $$;
