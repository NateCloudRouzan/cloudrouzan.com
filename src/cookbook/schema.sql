CREATE TABLE IF NOT EXISTS cookbook_posts (
 id TEXT PRIMARY KEY, recipe TEXT NOT NULL, author TEXT NOT NULL, note TEXT NOT NULL,
 created INTEGER NOT NULL, owner TEXT NOT NULL, mime TEXT NOT NULL, size INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS cookbook_thread ON cookbook_posts(recipe, created DESC);
CREATE TABLE IF NOT EXISTS cookbook_files (
 post TEXT REFERENCES cookbook_posts(id) ON DELETE CASCADE,
 part INTEGER, data BLOB NOT NULL, PRIMARY KEY(post,part)
);
CREATE TABLE IF NOT EXISTS cookbook_limits (client TEXT, created INTEGER);
CREATE INDEX IF NOT EXISTS cookbook_time ON cookbook_limits(created);
CREATE TABLE IF NOT EXISTS cookbook_settings (salt TEXT);
INSERT INTO cookbook_settings SELECT hex(randomblob(32)) WHERE NOT EXISTS (SELECT 1 FROM cookbook_settings);
CREATE TRIGGER IF NOT EXISTS cookbook_capacity BEFORE INSERT ON cookbook_posts BEGIN
 SELECT CASE WHEN NEW.size > 0 AND (SELECT coalesce(sum(size),0) FROM cookbook_posts)+NEW.size > 300000000
 THEN RAISE(ABORT,'media full') END;
 SELECT CASE WHEN (SELECT count(*) FROM cookbook_posts)>=20000 THEN RAISE(ABORT,'posts full') END;
END;
CREATE TRIGGER IF NOT EXISTS cookbook_throttle BEFORE INSERT ON cookbook_limits BEGIN
 DELETE FROM cookbook_limits WHERE created < NEW.created - 3600000;
 SELECT CASE WHEN (SELECT count(*) FROM cookbook_limits WHERE client=NEW.client)>=12
 OR (SELECT count(*) FROM cookbook_limits)>=150 THEN RAISE(ABORT,'slow down') END;
END;
