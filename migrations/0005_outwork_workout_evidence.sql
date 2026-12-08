CREATE TABLE outwork_workout_evidence (
  member_id TEXT NOT NULL REFERENCES outwork_members(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  activity TEXT NOT NULL,
  achieved TEXT NOT NULL,
  amount REAL NOT NULL,
  duration REAL NOT NULL,
  content_type TEXT NOT NULL,
  updated TEXT NOT NULL,
  PRIMARY KEY (member_id, id),
  UNIQUE (id)
);

CREATE TABLE outwork_workout_evidence_parts (
  member_id TEXT NOT NULL,
  id TEXT NOT NULL,
  part INTEGER NOT NULL,
  data TEXT NOT NULL,
  PRIMARY KEY (member_id, id, part),
  FOREIGN KEY (member_id, id) REFERENCES outwork_workout_evidence(member_id, id) ON DELETE CASCADE
);

CREATE TRIGGER outwork_workout_evidence_limit
BEFORE INSERT ON outwork_workout_evidence
WHEN NOT EXISTS (
  SELECT 1 FROM outwork_workout_evidence WHERE member_id = NEW.member_id AND id = NEW.id
) AND (
  SELECT count(*) FROM outwork_workout_evidence WHERE member_id = NEW.member_id
) >= 25
BEGIN
  SELECT RAISE(ABORT, 'Workout evidence limit reached');
END;
