# Ticket booking

Build an API that lets users reserve and confirm seats for events with limited capacity.

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| POST | `/events` | Create an event with N seats |
| GET | `/events/<id>` | Get the number of available seats |
| POST | `/reservations` | Reserve one seat for 5 minutes |
| POST | `/reservations/<id>/confirm` | Confirm a reservation |
| DELETE | `/reservations/<id>` | Cancel a reservation |

## Business rules

- Never oversell tickets, even under concurrent requests.
- Automatically release expired reservations.
- Prevent duplicate bookings.
- Make confirmation idempotent.

## Acceptance test

Send 1,000 concurrent reservation requests from distinct users for 10 available seats.
Exactly 10 requests must succeed and 990 must be rejected, with no overselling or unhandled exceptions.
