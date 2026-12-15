import json
import os
from urllib.request import Request, urlopen

url = os.environ.get("RQLITE_URL", "http://localhost:4003").rstrip("/")


def _post(endpoint: str, statements: list) -> list[dict]:
    req = Request(
        f"{url}/db/{endpoint}",
        data=json.dumps(statements).encode(),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urlopen(req, timeout=5) as response:
            body = json.load(response)
    except (OSError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"rqlite request failed at {url}") from exc

    if "error" in body:
        raise RuntimeError(body["error"])
    for result in body["results"]:
        if "error" in result:
            raise RuntimeError(result["error"])
    return body["results"]


def query(sql: str, *params) -> list:
    result = _post("query", [[sql, *params]])[0]
    return result.get("values", [])


def execute(sql: str, *params) -> int:
    result = _post("execute", [[sql, *params]])[0]
    return result.get("rows_affected", 0)


def init() -> None:
    _post(
        "execute?transaction",
        [
            """CREATE TABLE IF NOT EXISTS user (
                username TEXT PRIMARY KEY,
                created_at INTEGER NOT NULL
            )""",
            """CREATE TABLE IF NOT EXISTS plan (
                name TEXT PRIMARY KEY
            )""",
            """CREATE TABLE IF NOT EXISTS plan_price (
                plan_name TEXT NOT NULL,
                currency_code INTEGER NOT NULL CHECK(currency_code IN (1, 2)),
                monthly_price INTEGER NOT NULL CHECK(monthly_price >= 0),
                PRIMARY KEY (plan_name, currency_code),
                FOREIGN KEY (plan_name) REFERENCES plan(name)
            ) STRICT""",
            """CREATE TABLE IF NOT EXISTS subscription (
                username TEXT PRIMARY KEY,
                plan_name TEXT NOT NULL,
                status INTEGER NOT NULL CHECK(status IN (1, 2, 3, 4, 5)),
                created_at INTEGER NOT NULL,
                FOREIGN KEY (username) REFERENCES user(username),
                FOREIGN KEY (plan_name) REFERENCES plan(name)
            )""",
            """INSERT INTO plan (name) VALUES ('free'), ('pro'), ('team')
               ON CONFLICT(name) DO NOTHING""",
            """INSERT INTO plan_price (plan_name, currency_code, monthly_price) VALUES
                ('free', 1, 0),
                ('free', 2, 0),
                ('pro', 1, 2000),
                ('pro', 2, 7500),
                ('team', 1, 5000),
                ('team', 2, 18750)
               ON CONFLICT(plan_name, currency_code) DO NOTHING""",
        ],
    )
