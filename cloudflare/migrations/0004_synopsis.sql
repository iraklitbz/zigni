CREATE TABLE IF NOT EXISTS synopsis_jobs (
  work_id TEXT PRIMARY KEY,
  started_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS synopsis_sources (
  work_id TEXT PRIMARY KEY REFERENCES books(work_id) ON DELETE CASCADE,
  origin TEXT NOT NULL,
  links TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS synopsis_budget (
  day TEXT PRIMARY KEY,
  attempts INTEGER NOT NULL
);
