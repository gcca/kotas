# Simplee

Build a Zig HTTP framework that routes requests by path and lets handlers set headers, status codes and response bodies.

## Example endpoints

| Method | Path | Description |
| --- | --- | --- |
| GET | `/` | Return the index |
| GET | `/readyz` | Check readiness |
| GET | `/custom` | Return JSON |
| GET | `/optional?len=<n>` | Parse an unsigned integer, defaulting to 99 |
| GET | `/status?s=<code>` | Return a supported status code |

## Routing rules

- Match the path independently of the query string.
- Return 404 for unknown paths and 400 for invalid `len` values.

## Acceptance test

Request `/optional?len=7` and expect `Response: len=7`. Repeat with `len=abc` and expect HTTP 400.

## Future ideas

- Add middleware for request logging.
