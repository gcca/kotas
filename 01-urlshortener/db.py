import json
import os
from urllib.request import urlopen, Request

URL = os.environ.get("RQLITE_NODES", "http://localhost:4003").rstrip("/")


def _post(ep: str, stmts: list) -> list[dict]:
    url = f"{URL}/db/{ep}"
    try:
        with urlopen(
            Request(
                url,
                data=json.dumps(stmts).encode(),
                headers={"Content-Type": "application/json"},
            )
        ) as res:
            body = json.load(res)
    except (OSError, json.JSONDecodeError) as err:
        raise RuntimeError(f"db request failed at {url}") from err

    if "error" in body:
        raise RuntimeError(body["error"])

    for r in body["results"]:
        if "error" in r:
            raise RuntimeError(r["error"])

    return body["results"]


def query(s: str, *ps):
    res = _post("query", [[s, *ps]])[0]
    return res.get("values", [])


def execute(s: str, *ps):
    res = _post("execute", [[s, *ps]])[0]
    return res.get("rows_affected", [])


def init() -> None:
    execute("""\
CREATE TABLE IF NOT EXISTS map(
url TEXT PRIMARY KEY,
shortened_url TEXT UNIQUE
)""")
