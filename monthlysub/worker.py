import datetime
import json
import logging
import os
import time

import pika
import pymemcache

import db
import utils

logger = logging.getLogger(__name__)

queue = os.environ.get("QUEUE", "$sub")

cache = pymemcache.Client(os.environ.get("CACHE_NODES", "localhost:11211"))


def callback(ch, method, _, body) -> None:
    tag = method.delivery_tag

    try:
        msg = json.loads(body)
    except ValueError:
        logger.exception("Invalid JSON")
        ch.basic_reject(delivery_tag=tag, requeue=False)
        return
        
    if not isinstance(msg, dict) :
        logger.error("Invalid subscription message")
        ch.basic_reject(delivery_tag=tag, requeue=False)
        return
            
    action = msg["action"]

    if action == "subscribe":
        try:
            run_subscribe(msg)
        except Exception:
            logger.exception("Subscription processing failed")
            ch.basic_nack(delivery_tag=tag, requeue=True)
            return
    else:
        logger.warning("Unsupported action: %s", action)

    ch.basic_ack(delivery_tag=tag)


def run_subscribe(msg: dict) -> None:
    username = msg["username"]

    cache_prefix = utils.subscription_cache_prefix(username)
    cache_status_key = f"{cache_prefix}status"

    rows_subs = db.query(
        "SELECT 1 FROM subscription WHERE username = ?", username
    )
    if rows_subs:
        logger.info("Already subscribed: %s", username)
        cache.delete(cache_status_key)
        return

    cache.set(cache_status_key, b"inprogress", 600, False)
    
    cache_payload_key = f"{cache_prefix}payload"
    payload = cache.get(cache_payload_key)

    if payload is None:
        logger.error("Missing payload for %s", username)
        cache.set(cache_status_key, b"unavailable", 600)
        return

    data = json.loads(payload)
    plan_name = data["plan_name"]
    
    rows_plan = db.query("SELECT 1 FROM plan WHERE name = ?", plan_name)
    if not rows_plan:
        logger.warning("User sent invalid plan")
        cache.set(cache_status_key, b"error", 600)
        return

    created_at = int(datetime.datetime.now(datetime.UTC).timestamp())

    db.execute(
        "INSERT INTO subscription(username, plan_name, status, created_at) "
        "VALUES(?, ?, ?, ?) "
        "ON CONFLICT(username) DO NOTHING",
        username,
        plan_name,
        1,
        created_at,
    )

    cache.delete(cache_payload_key)
    cache.delete(cache_status_key)


with pika.Connection(
    pika.ConnectionParameters(
        host=os.environ.get("MQ_NODES", "localhost"),
        port=5672,
        credentials=pika.PlainCredentials(
            os.environ.get("MQ_USER", "mq"),
            os.environ.get("MQ_PASSWORD", "mq"),
        ),
    )
) as conn:
    ch = conn.channel()
    ch.queue_declare(queue, durable=True)
    ch.basic_qos(prefetch_count=1)
    ch.basic_consume(
        queue=queue,
        on_message_callback=callback,
        auto_ack=False,
    )
    logger.warning("Worker started")
    try:
        while conn.is_open and ch.is_open:
            time.sleep(2)
    except KeyboardInterrupt:
        pass
