import datetime
import enum
import itertools
import json
import logging
import operator
import os

import pymemcache
from flask import Flask, Response, jsonify, request

import db
import mq
import utils

logger = logging.getLogger(__name__)

cache = pymemcache.PooledClient(
    os.environ.get("CACHE_NODES", "localhost:11211")
)
db.init()
mq.init()

app = Flask("monthlyflask")


@app.get("/readyz")
def health():
    return "🍻"


@app.post("/a/user")
def a_user_create():
    data = request.json

    try:
        username = data["username"]
    except KeyError:
        return "Field `username` not in request body", 400

    cache_created_prefix = "a:user-created:"
    cache_created_key = f"{cache_created_prefix}{username}"
    if cache.touch(cache_created_key, 300, False):
        return "Already created", 409

    created_at = int(datetime.datetime.now(datetime.UTC).timestamp())

    inserted = db.execute(
        "INSERT INTO user(username, created_at) VALUES(?, ?) "
        "ON CONFLICT(username) DO NOTHING",
        username,
        created_at,
    )

    cache.set(cache_created_key, b"", 300, False)

    if not inserted:
        return "Already created", 409

    cache.delete("f:users", False)

    return "OK", 201


@app.get("/a/plans")
def a_plan_list():
    cache_key = "a:plans"
    data = cache.get(cache_key)
    if data:
        return Response(data, mimetype="application/json")

    rows = db.query(
        "SELECT p.name, pp.currency_code, pp.monthly_price"
        "FROM plan p"
        "LEFT JOIN plan_price pp ON pp.plan_name = p.name"
        "ORDER BY p.name, pp.currency_code"
    )
    plans = [
        {
            "name": name,
            "prices": [
                {
                    "currency_code": PlanCurrencyCode(code).name,
                    "monthly_price": utils.format_cents(price),
                }
                for _, code, price in price_rows
                if code is not None
            ],
        }
        for name, price_rows in itertools.groupby(
            rows, key=operator.itemgetter(0)
        )
    ]
    res = jsonify(plans)
    cache.set(cache_key, res.get_data(), 300)
    return res


@app.get("/f/users")
def f_users():
    cache_key = "f:users"
    data = cache.get(cache_key)
    if data:
        return Response(data, mimetype="application/json")

    rows = db.query("SELECT username, created_at FROM user LIMIT 99")
    users = [
        {
            "username": username,
            "created_at": utils.format_timestamp(created_at),
        }
        for username, created_at in rows
    ]
    res = jsonify(users)
    cache.set(cache_key, res.get_data(), 300)
    return res


@app.post("/f/subscriptions/simple/add")
def f_subscriptions_simple_add():
    data = request.json

    if not isinstance(data, dict):
        return "Expected a JSON", 400

    missing = [k for k in ("username", "plan") if k not in data]

    if missing:
        return f"Missing fields: {', '.join(missing)}", 400

    username = data["username"]
    if not isinstance(username, str) or not username:
        return f"Invalid field username: {username}", 400

    plan_name = data["plan"]
    if not isinstance(plan_name, str):
        return f"Invalid field plan: {plan_name}", 400

    try:
        valid_plan_names = utils.fetch_valid_plan_names(cache)
    except OSError, RuntimeError:
        logger.exception("Failed to retrieve plans")
        return "Subscriptions unavailable", 503

    if plan_name not in valid_plan_names:
        return (
            f"Invalid plan: {plan_name}. Valids: {', '.join(valid_plan_names)}",
            400,
        )

    rows_subd = db.query(
        "SELECT 1 FROM subscription WHERE username = ?", username
    )
    if rows_subd:
        return "Processed", 202

    cache_prefix = utils.subscription_cache_prefix(username)
    cache_status_key = f"{cache_prefix}status"

    if not cache.add(cache_status_key, b"created", 600, False):
        match cache.get(cache_status_key):
            case b"error":
                return "Subscription processing failed", 422
            case b"unavailable":
                return "Subscription service unavailable", 503
            case _:
                return "In progress", 202

    cache_payload_key = f"{cache_prefix}payload"

    try:
        payload = json.dumps({"plan_name": plan_name}).encode()
        if not cache.set(cache_payload_key, payload, 600, False):
            raise RuntimeError("Failed to cache subscription payload")

        mq.publish({"action": "subscribe", "username": username})
    except Exception:
        logger.exception("Publish subscribe")
        cache.delete(cache_payload_key)
        cache.delete(cache_status_key)
        return "Subscriptions unavailable", 503

    return "Processing", 202


@app.get("/f/subscriptions/status/<username>")
def f_subscriptions_status(username: str):
    cache_prefix = utils.subscription_cache_prefix(username)
    cache_status_key = f"{cache_prefix}status"

    status = cache.get(cache_status_key)

    match status:
        case b"unavailable":
            return "Subscription service unavailable", 503
        case b"error":
            return "Subscription processing failed", 422
        case b"created" | b"inprogress":
            return (
                f"Pending subscriptions for '{username}' with status={status.decode()}",
                202,
            )

    cache_subscription_key = f"f:subscription:{username}"
    res = cache.get(cache_subscription_key)
    if res:
        return Response(res, mimetype="application/json")

    rows = db.query(
        """\
SELECT
  s.plan_name,
  s.status,
  s.created_at,
  (
    SELECT json_group_object(p.currency_code, p.monthly_price)
    FROM plan_price p WHERE p.plan_name = s.plan_name
  ) AS plan_prices
FROM subscription s
WHERE username = ?""",
        username,
    )

    if not rows:
        return f"Already not subscription for '{username}'", 202

    data = {
        "username": username,
        "plan": {
            "name": rows[0][0],
            "prices": {
                PlanCurrencyCode(int(code)).name: utils.format_cents(price)
                for code, price in json.loads(rows[0][3]).items()
            },
        },
        "status": SubscriptionStatus(rows[0][1]).name,
        "created_at": utils.format_timestamp(rows[0][2]),
    }

    res = jsonify(data)
    cache.set(cache_subscription_key, res.get_data(), 300)

    return res


@enum.unique
class PlanCurrencyCode(enum.IntEnum):
    USD = 1
    PEN = 2


@enum.unique
class SubscriptionStatus(enum.IntEnum):
    ACTIVE = 1
    TRIALING = 2
    PAST_DUE = 3
    PAUSED = 4
    CANCELED = 5
