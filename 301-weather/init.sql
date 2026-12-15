CREATE TABLE IF NOT EXISTS city (
  slug TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  latitude REAL NOT NULL CHECK (latitude BETWEEN -180 AND 180),
  longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
) WITHOUT ROWID;

INSERT INTO city (slug, name, latitude, longitude) VALUES
  ('lima', 'Lima', -12.0464, -77.0428),
  ('cusco', 'Cusco', -13.5319, -71.9675),
  ('arequipa', 'Arequipa', -16.4090, -71.5375)
ON CONFLICT (slug) DO NOTHING;
