CREATE TABLE IF NOT EXISTS ai_devices (
  hash TEXT PRIMARY KEY,
  created INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS portraits (
  id TEXT PRIMARY KEY,
  pass_hash TEXT NOT NULL REFERENCES ai_devices(hash),
  request_key TEXT NOT NULL,
  created INTEGER NOT NULL,
  state TEXT NOT NULL CHECK (state IN ('pending', 'ready', 'failed')),
  image TEXT,
  published INTEGER NOT NULL DEFAULT 0,
  UNIQUE (pass_hash, request_key)
);
CREATE TABLE IF NOT EXISTS gallery_entries (
  id TEXT PRIMARY KEY REFERENCES portraits(id),
  name TEXT NOT NULL,
  element TEXT NOT NULL,
  stage TEXT NOT NULL,
  created INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS reward_grants (
  hash TEXT PRIMARY KEY,
  amount INTEGER NOT NULL CHECK (amount BETWEEN 1 AND 500),
  source TEXT NOT NULL,
  receipt TEXT UNIQUE,
  device TEXT REFERENCES ai_devices(hash)
);
CREATE TABLE IF NOT EXISTS evolution_spends (
  device TEXT NOT NULL REFERENCES ai_devices(hash),
  creature TEXT NOT NULL,
  stage INTEGER NOT NULL CHECK (stage IN (1, 2)),
  cost INTEGER NOT NULL CHECK (cost IN (15, 30)),
  PRIMARY KEY (device, creature, stage)
);
CREATE INDEX IF NOT EXISTS reward_grants_device ON reward_grants(device);
