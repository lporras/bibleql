-- Optional v1 extension. One row per contributing origin.
CREATE TABLE IF NOT EXISTS cross_references (
  source TEXT NOT NULL,
  target TEXT NOT NULL,
  origin TEXT NOT NULL,
  category TEXT NOT NULL,
  help_es TEXT,
  help_en TEXT,
  excluded_sources TEXT NOT NULL,
  PRIMARY KEY (source, target, origin)
) WITHOUT ROWID;
