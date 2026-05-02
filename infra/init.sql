CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TABLE fall_events (
  id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  device_id    TEXT NOT NULL,
  detected_at  TIMESTAMPTZ NOT NULL,
  confidence   FLOAT,
  confirmed    BOOLEAN DEFAULT NULL,
  snapshot     JSONB,
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE devices (
  device_id    TEXT PRIMARY KEY,
  status       TEXT DEFAULT 'offline',
  last_seen    TIMESTAMPTZ
);

CREATE TABLE fcm_tokens (
  id           SERIAL PRIMARY KEY,
  user_id      TEXT NOT NULL,
  token        TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX ON fall_events (detected_at DESC);
CREATE INDEX ON fall_events (device_id, detected_at DESC);
