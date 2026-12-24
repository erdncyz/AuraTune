CREATE TABLE IF NOT EXISTS devices (
  token TEXT PRIMARY KEY, uid TEXT NOT NULL, lang TEXT NOT NULL, updated INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS devices_uid ON devices(uid);
-- Every push has a key, so the same event never rings twice.
CREATE TABLE IF NOT EXISTS sent (key TEXT PRIMARY KEY, uid TEXT NOT NULL, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS sent_uid ON sent(uid, at);
