CREATE TABLE IF NOT EXISTS editorial_illustrations (
  slug TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  aliases TEXT NOT NULL CHECK(json_type(aliases)='array'),
  works TEXT NOT NULL CHECK(json_type(works)='array'),
  allow_manual INTEGER NOT NULL DEFAULT 0,
  drawing TEXT NOT NULL CHECK(json_type(drawing)='object'),
  revision TEXT NOT NULL
);
