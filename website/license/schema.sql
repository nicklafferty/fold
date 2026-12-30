CREATE TABLE IF NOT EXISTS deliveries (
  session TEXT PRIMARY KEY,
  created INTEGER NOT NULL,
  due INTEGER,
  attempts INTEGER NOT NULL DEFAULT 0,
  recipient TEXT,
  sent INTEGER,
  requested INTEGER
);
CREATE INDEX IF NOT EXISTS due ON deliveries(due);
CREATE INDEX IF NOT EXISTS by_recipient ON deliveries(recipient, created DESC);
CREATE TABLE IF NOT EXISTS imports (name TEXT PRIMARY KEY, cursor TEXT);
