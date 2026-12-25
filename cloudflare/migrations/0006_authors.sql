CREATE TABLE IF NOT EXISTS author_profiles (
  name_key TEXT PRIMARY KEY,
  qid TEXT,
  profile TEXT NOT NULL CHECK(json_valid(profile)),
  updated INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS author_qid ON author_profiles(qid);
CREATE TABLE IF NOT EXISTS author_portraits (
  qid TEXT PRIMARY KEY,
  drawing TEXT NOT NULL CHECK(json_valid(drawing)),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
