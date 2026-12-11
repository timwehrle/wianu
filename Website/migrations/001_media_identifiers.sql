CREATE TABLE media_identifiers (
    provider text NOT NULL CHECK (provider ~ '^[a-z][a-z0-9_]{0,31}$'),
    external_id text COLLATE "C" NOT NULL CHECK (length(external_id) BETWEEN 1 AND 128),
    tmdb_id integer NOT NULL CHECK (tmdb_id > 0),
    media_type text NOT NULL CHECK (media_type IN ('movie', 'tv')),
    source text NOT NULL CHECK (btrim(source) <> ''),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (provider, external_id)
);

CREATE INDEX media_identifiers_tmdb_idx ON media_identifiers (media_type, tmdb_id);
