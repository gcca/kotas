# URL shortener

Build an API that shortens URLs and restores the original address.

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| GET | `/s/<url>` | Create or reuse a short code |
| GET | `/u/<code>` | Return the original URL as text |

## Business rules

- Accept HTTP and HTTPS URLs with a host. Reject invalid URLs with 400.
- Preserve encoded paths and query strings. Return 404 for unknown codes.

## Acceptance test

Shorten `https://example.org/a%2Fb?q=1` twice. Both calls must return the same code, and resolving it must reproduce the exact URL.

## Future ideas

- Support expiring links and count lookups.
