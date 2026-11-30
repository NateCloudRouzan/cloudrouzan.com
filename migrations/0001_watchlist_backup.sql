CREATE TABLE IF NOT EXISTS watchlist_backup (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  revision TEXT NOT NULL,
  backup TEXT NOT NULL
);
