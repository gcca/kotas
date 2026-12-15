# Todo

Build a Go web app that displays tasks from rqlite and refreshes the list with htmx.

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| GET | `/todo` | Render the Todo page |
| GET | `/todo/list` | Render task titles as an HTML fragment |

## Business rules

- Load the list when the page opens and show up to 50 tasks.
- Refresh only the list when the user clicks Update.

## Acceptance test

Open `/todo` with one task in the database. Insert a second task and click Update. Both titles must appear without a full page reload.

## Future ideas

- Add tasks from the page and save checkbox changes.
