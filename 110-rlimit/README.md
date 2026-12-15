# Rate limiter

Build an HTTP API that limits requests per client using a sliding window.

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| GET | `/check/<client>` | Consume one request if allowed |
| GET | `/status/<client>` | Return remaining requests and reset time |
| DELETE | `/reset/<client>` | Reset a client's quota |

## Business rules

- Allow 100 requests per client in any rolling 60-second window.
- Return HTTP 429 when the limit is exceeded.
- Include a `Retry-After` header on rejected requests.
- Guarantee correctness under concurrent requests.
- Automatically remove inactive clients from memory.

## Acceptance test

Send 1,000 concurrent requests from the same client within one second.
Exactly 100 must succeed and 900 must return HTTP 429.
After 60 seconds without requests, all 100 slots must be available again.

## Future ideas

- Implement a token bucket and compare both algorithms.
- Support distributed rate limiting with Redis.
- Integrate the rate limiter as middleware into `104-simplee`.
