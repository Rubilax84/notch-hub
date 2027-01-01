-- Times are seconds since 1970, a day is that divided by 86400, in UTC.
CREATE TABLE links (
  secret BLOB PRIMARY KEY, -- SHA-256
  code BLOB UNIQUE, -- SHA-256; NULL once used
  chat INTEGER, -- NULL until linked
  name TEXT, -- the first name in Telegram, gone within about an hour
  made INTEGER NOT NULL,
  used INTEGER NOT NULL,
  day INTEGER NOT NULL DEFAULT 0, -- the one that "sent" counts
  sent INTEGER NOT NULL DEFAULT 0,
  last INTEGER NOT NULL DEFAULT 0
) WITHOUT ROWID;
CREATE INDEX links_chat ON links(chat) WHERE chat IS NOT NULL;

CREATE TABLE days (
  day INTEGER PRIMARY KEY,
  links INTEGER NOT NULL DEFAULT 0,
  sent INTEGER NOT NULL DEFAULT 0
);

-- So that one statement checks the limits and counts, both for the link and for everybody.
CREATE TRIGGER count_link AFTER INSERT ON links BEGIN
  INSERT INTO days (day, links) VALUES (NEW.made / 86400, 1) ON CONFLICT (day) DO UPDATE SET links = links + 1;
END;
CREATE TRIGGER count_sent AFTER UPDATE OF sent ON links BEGIN
  INSERT INTO days (day, sent) VALUES (NEW.day, 1) ON CONFLICT (day) DO UPDATE SET sent = sent + 1;
END;
