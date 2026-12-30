CREATE TABLE IF NOT EXISTS schedules (
  id TEXT PRIMARY KEY,
  routine_id TEXT NOT NULL,
  routine_name TEXT NOT NULL,
  time TEXT NOT NULL,
  days TEXT NOT NULL,
  time_zone TEXT NOT NULL,
  enabled INTEGER NOT NULL,
  once INTEGER NOT NULL,
  enabled_at TEXT,
  kind TEXT NOT NULL DEFAULT 'clock',
  place_name TEXT,
  latitude REAL,
  longitude REAL
);

CREATE TABLE IF NOT EXISTS runs (
  id TEXT PRIMARY KEY,
  schedule_id TEXT NOT NULL,
  routine_id TEXT NOT NULL,
  routine_name TEXT NOT NULL,
  scheduled_for TEXT NOT NULL,
  result TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS handled (
  slot TEXT PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS skipped (
  slot TEXT PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
