CREATE TABLE outwork_record_activity (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  recipient_id TEXT NOT NULL REFERENCES outwork_members(id) ON DELETE CASCADE,
  actor_id TEXT NOT NULL REFERENCES outwork_members(id) ON DELETE CASCADE,
  metric TEXT NOT NULL,
  period TEXT NOT NULL,
  value REAL NOT NULL,
  achieved TEXT NOT NULL,
  source TEXT NOT NULL,
  created TEXT NOT NULL,
  UNIQUE(recipient_id, actor_id, metric, period, achieved, value)
);

CREATE INDEX outwork_activity_recipient ON outwork_record_activity(recipient_id, created DESC);
