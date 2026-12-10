CREATE TABLE outwork_workout_alert_preferences (
  member_id TEXT PRIMARY KEY REFERENCES outwork_members(id) ON DELETE CASCADE,
  share_since INTEGER,
  device_token TEXT
);

CREATE TABLE outwork_workout_alert_events (
  member_id TEXT NOT NULL REFERENCES outwork_members(id) ON DELETE CASCADE,
  workout_id TEXT NOT NULL,
  ended_at INTEGER NOT NULL,
  PRIMARY KEY (member_id, workout_id)
);

CREATE INDEX outwork_workout_alert_events_age ON outwork_workout_alert_events(ended_at);
