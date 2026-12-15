PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS user (
  id INTEGER PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS todo (
  id INTEGER PRIMARY KEY,
  username TEXT NOT NULL REFERENCES user(username) ON UPDATE CASCADE ON DELETE RESTRICT,
  title TEXT NOT NULL,
  completed INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
) WITHOUT ROWID;

CREATE INDEX IF NOT EXISTS idx_todo_username ON todo(username);

INSERT INTO user (id, username) VALUES
  (1, 'todoer'),
ON CONFLICT (username) DO NOTHING;

INSERT INTO todo (id, username, title) VALUES
  (1, 'todoer', 'See language progn'),
  (2, 'todoer', 'Explore pug template'),
  (3, 'todoer', 'Implement doto application')
ON CONFLICT (id) DO NOTHING;
