import json
import os
import threading

import pika

lock = threading.Lock()


def publish(payload: dict, queue: str = "$sub") -> None:
    with lock:
        if conn.is_closed:
            init()
        con = conn

    ch = con.channel()
    try:
        ch.queue_declare(queue, durable=True)
        ch.basic_publish(
            exchange="",
            routing_key=queue,
            body=json.dumps(payload).encode(),
            properties=pika.BasicProperties(
                content_type="application/json",
                delivery_mode=2,
            ),
            mandatory=True,
        )
    finally:
        ch.close()


def init() -> None:
    global conn

    parameters = pika.ConnectionParameters(
        host=os.environ.get("MQ_NODES", "localhost"),
        port=5672,
        credentials=pika.PlainCredentials(
            os.environ.get("MQ_USER", "mq"),
            os.environ.get("MQ_PASSWORD", "mq"),
        ),
    )
    conn = pika.Connection(parameters)
