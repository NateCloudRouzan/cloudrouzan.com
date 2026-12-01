CREATE TABLE outwork_groups (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  invite_hash TEXT NOT NULL UNIQUE
);

CREATE TABLE outwork_members (
  id TEXT PRIMARY KEY,
  group_id TEXT NOT NULL REFERENCES outwork_groups(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  UNIQUE (group_id, name COLLATE NOCASE)
);

CREATE TABLE outwork_scores (
  member_id TEXT NOT NULL REFERENCES outwork_members(id) ON DELETE CASCADE,
  metric TEXT NOT NULL,
  period TEXT NOT NULL,
  value REAL NOT NULL CHECK (value > 0),
  achieved TEXT NOT NULL,
  source TEXT NOT NULL,
  updated TEXT NOT NULL,
  PRIMARY KEY (member_id, metric, period)
);

CREATE INDEX outwork_score_period ON outwork_scores(metric, period);
