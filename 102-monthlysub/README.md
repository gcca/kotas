# Monthly subscriptions

Build an API that processes monthly subscriptions asynchronously.

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| POST | `/a/user` | Register a username |
| GET | `/a/plans` | List plans and monthly prices by currency |
| GET | `/f/users` | List registered users |
| POST | `/f/subscriptions/simple/add` | Request a subscription with `username` and `plan` |
| GET | `/f/subscriptions/status/<username>` | Check processing status and plan details |

## Business rules

- Reject unknown plans and duplicate usernames.
- Allow only one subscription per user, even when requests are retried.

## Acceptance test

Register a user and request the `pro` plan twice. After the worker finishes, verify one active subscription for that user.

## Future ideas

- Add recurring payments and retry failed charges.
