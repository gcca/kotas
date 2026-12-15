import datetime
import hashlib

import db


def format_cents(value: int) -> str:
    q, r = divmod(value, 100)
    return f"{q}.{r:02d}"


def format_timestamp(value: int) -> str:
    return datetime.datetime.fromtimestamp(value, datetime.UTC).isoformat()


def fetch_valid_plan_names(cache) -> list:
    key = "f:subscriptions:plan:valid-names"

    cached = cache.get(key)
    if cached:
        return cached.decode().split(",") if cached else []

    rows = db.query("SELECT name FROM plan LIMIT 100")
    names = [r[0] for r in rows]

    cache.set(key, ",".join(names).encode(), 600)

    return names


def subscription_cache_prefix(username: str) -> str:
    digest = hashlib.sha256(username.encode()).hexdigest()
    return f"f:subscriptions:task:{digest}:"
