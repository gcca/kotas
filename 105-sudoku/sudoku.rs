use std::collections::HashMap;
use std::fmt;
use std::sync::{LazyLock, RwLock};

use axum::{
    Form, Router,
    http::StatusCode,
    routing::{get, post},
};
use tokio::net::TcpListener;

struct Sudoku {
    board: String,
}

static SUDOKU: LazyLock<RwLock<Sudoku>> = LazyLock::new(|| RwLock::new(Sudoku::new()));

impl Sudoku {
    fn new() -> Self {
        Self {
            board: "0".repeat(81),
        }
    }

    fn play(&mut self, row: usize, col: usize, val: u8) -> Result<(), &'static str> {
        if !(1..=9).contains(&row) || !(1..=9).contains(&col) {
            return Err("Invalid coord");
        }

        if !(1..=9).contains(&val) {
            return Err("Invalid val");
        }

        let i = (row - 1) * 9 + (col - 1);
        self.board.replace_range(i..i + 1, &val.to_string());

        Ok(())
    }
}

impl fmt::Display for Sudoku {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        writeln!(f, "┌───────┬───────┬───────┐")?;

        for (i, row) in self.board.as_bytes().chunks(9).enumerate() {
            if i > 0 && i % 3 == 0 {
                writeln!(f, "├───────┼───────┼───────┤")?;
            }

            for (j, &cell) in row.iter().enumerate() {
                if j % 3 == 0 {
                    write!(f, "│ ")?;
                }

                let digit = if cell == b'0' { '·' } else { cell as char };
                write!(f, "{digit} ")?;
            }
            writeln!(f, "│")?;
        }
        write!(f, "└───────┴───────┴───────┘")
    }
}

#[tokio::main]
async fn main() {
    let app = Router::new()
        .route("/readyz", get(readyz))
        .route("/show", get(show))
        .route("/play", post(play));
    let listener = TcpListener::bind("0.0.0.0:8000").await.unwrap();
    axum::serve(listener, app).await.unwrap();
}

async fn readyz() -> &'static str {
    "🍻"
}

async fn show() -> String {
    let sudoku = SUDOKU.read().unwrap();
    sudoku.to_string()
}

async fn play(
    Form(form): Form<HashMap<String, String>>,
) -> Result<String, (StatusCode, &'static str)> {
    let invalid = (StatusCode::BAD_REQUEST, "Expected r,c,v");

    let input = form.get("c").ok_or(invalid)?;
    let mut parts = input.split(',');

    let row = parts.next().ok_or(invalid)?.parse().map_err(|_| invalid)?;
    let col = parts.next().ok_or(invalid)?.parse().map_err(|_| invalid)?;
    let val = parts.next().ok_or(invalid)?.parse().map_err(|_| invalid)?;

    if parts.next().is_some() {
        return Err(invalid);
    }

    let mut sudoku = SUDOKU.write().unwrap();

    sudoku
        .play(row, col, val)
        .map_err(|err| (StatusCode::BAD_REQUEST, err))?;

    Ok(sudoku.to_string())
}
