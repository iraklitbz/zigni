CREATE TABLE IF NOT EXISTS authors (
  qid TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  normalized_name TEXT NOT NULL,
  wikipedia_url TEXT,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS authors_by_name ON authors(normalized_name);
CREATE TABLE IF NOT EXISTS book_authors (
  work_id TEXT NOT NULL REFERENCES books(work_id) ON DELETE CASCADE,
  qid TEXT NOT NULL REFERENCES authors(qid) ON DELETE CASCADE,
  PRIMARY KEY(work_id,qid)
);
CREATE INDEX IF NOT EXISTS books_by_author ON book_authors(qid,work_id);

INSERT OR IGNORE INTO authors(qid,name,normalized_name,wikipedia_url) VALUES
  ('Q868','Aristóteles','aristoteles','https://es.wikipedia.org/wiki/Arist%C3%B3teles'),
  ('Q12807','Umberto Eco','umberto eco','https://es.wikipedia.org/wiki/Umberto_Eco');
INSERT OR IGNORE INTO book_authors(work_id,qid)
  SELECT work_id,'Q12807' FROM books WHERE work_id='OL8996439W';
