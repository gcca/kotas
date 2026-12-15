# Sudoku

Build an HTTP API for playing on a shared 9×9 Sudoku board.

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| GET | `/show` | Display the board with 3×3 borders |
| POST | `/play` | Submit form field `c=row,column,value` and return the updated board |

## Business rules

- Number rows from top to bottom and columns from left to right, starting at 1.
- Accept coordinates and values from 1 to 9. Reject invalid moves with 400.
- Share the in-memory board across requests.

## Acceptance test

Submit `c=5,2,3` to `/play`. Verify that `/show` displays 3 in row 5, column 2.

## Future ideas

- Reject duplicate digits in each row, column and 3×3 box.
