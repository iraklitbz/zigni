-- Caché pública por obra. Las citas y cuentas personales quedan fuera de estas tablas.
CREATE TABLE books (
    work_id TEXT PRIMARY KEY NOT NULL,
    title TEXT NOT NULL,
    authors TEXT NOT NULL DEFAULT '',
    synopsis TEXT NOT NULL DEFAULT '',
    cover_url TEXT,
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE book_illustrations (
    work_id TEXT NOT NULL REFERENCES books(work_id) ON DELETE CASCADE,
    version INTEGER NOT NULL CHECK (version > 0),
    drawing TEXT NOT NULL CHECK (json_valid(drawing) AND json_type(drawing) = 'object'),
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (work_id, version)
);
