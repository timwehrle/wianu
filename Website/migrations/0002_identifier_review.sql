GRANT SELECT ON media_identifiers, unresolved_identifiers TO wianu_app;
--> statement-breakpoint
GRANT INSERT (provider, external_id, tmdb_id, media_type, source),
      UPDATE (tmdb_id, media_type, source, updated_at)
    ON media_identifiers TO wianu_app;
--> statement-breakpoint
GRANT SELECT, INSERT, DELETE, UPDATE (requests, last_seen)
    ON identifier_misses TO wianu_app;
