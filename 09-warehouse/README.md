# Warehouse

Build an interactive Rust CLI that tracks product stock in memory.

## Commands

| Command | Description |
| --- | --- |
| `add <name> <quantity>` | Create a product or add to its stock |
| `get <name>` | Show the current quantity |
| `remove <name> <quantity>` | Subtract from a product's stock |
| `list` | Show all product names and quantities |
| `help` | Show available commands |
| `quit` | Exit the program |

## Business rules

- Use single-word product names and nonnegative 32-bit unsigned quantities.
- Add to an existing product's quantity without creating a duplicate.
- Reject invalid arguments, overflow and insufficient stock without changing inventory.
- Keep products in the list when their stock reaches zero.

## Acceptance test

Run `cargo run` and enter `add apple 10`, `add apple 5`, then `remove apple 3`.
Verify that `get apple` returns `12`. Enter `remove apple 13` and expect
`ERROR: Insufficient stock`. Verify that `get apple` still returns `12`.

## Future ideas

- Save inventory to disk between sessions.
- Track the history of stock changes for each product.
