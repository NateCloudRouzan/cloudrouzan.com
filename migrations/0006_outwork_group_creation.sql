ALTER TABLE outwork_groups ADD COLUMN description TEXT;
ALTER TABLE outwork_groups ADD COLUMN created_on TEXT;
ALTER TABLE outwork_groups ADD COLUMN creation_bucket TEXT;

CREATE INDEX outwork_group_creation_limits ON outwork_groups(created_on, creation_bucket)
WHERE created_on IS NOT NULL;

CREATE TRIGGER outwork_group_creation_limit
BEFORE INSERT ON outwork_groups
WHEN NEW.created_on IS NOT NULL AND (
  (SELECT count(*) FROM outwork_groups WHERE created_on = NEW.created_on AND creation_bucket = NEW.creation_bucket) >= 5
  OR (SELECT count(*) FROM outwork_groups WHERE created_on = NEW.created_on) >= 100
)
BEGIN
  SELECT RAISE(ABORT, 'Outwrk group creation limit');
END;

CREATE TRIGGER outwork_created_group_first_organizer
AFTER INSERT ON outwork_members
WHEN EXISTS (SELECT 1 FROM outwork_groups WHERE id = NEW.group_id AND created_on IS NOT NULL)
  AND (SELECT count(*) FROM outwork_members WHERE group_id = NEW.group_id) = 1
BEGIN
  INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
  VALUES (NEW.id, 'challenge-schedule-owner', 'all', 1, 'owner', 'health', datetime('now'));
END;

CREATE TRIGGER outwork_created_group_next_organizer
AFTER DELETE ON outwork_members
WHEN EXISTS (SELECT 1 FROM outwork_groups WHERE id = OLD.group_id AND created_on IS NOT NULL)
  AND NOT EXISTS (
    SELECT 1 FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
    WHERE m.group_id = OLD.group_id AND s.metric = 'challenge-schedule-owner' AND s.period = 'all'
  )
BEGIN
  INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
  SELECT id, 'challenge-schedule-owner', 'all', 1, 'owner', 'health', datetime('now')
  FROM outwork_members WHERE group_id = OLD.group_id ORDER BY rowid LIMIT 1;
END;
