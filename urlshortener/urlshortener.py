from urllib.parse import urlsplit

from flask import Flask, request

import db
from _urlshortener import shorten_url

db.init()

app = Flask("URLShortener")


@app.get("/health")
def health():
    return "🍻"


@app.get("/u/<path:s>")
def unshorten(s: str):
    rows = db.query("SELECT url FROM map WHERE shortened_url = ?", s)
    if rows:
        return rows[0][0]

    return "No Shortened URL", 404


@app.get("/s/<path:_>")
def shorten(_):
    uri = request.environ.get("RAW_URI") or request.environ["REQUEST_URI"]
    s = uri[3:]
    
    try:
        validate_url(s)
    except:
        return "Invalid URL", 400

    rows = db.query("SELECT shortened_url FROM map WHERE url = ?", s)
    if rows:
        return rows[0][0]

    shortened_url = shorten_url(s)

    db.execute(
        "INSERT INTO map(url, shortened_url) VALUES (?, ?)",
        s,
        shortened_url,
    )

    return shortened_url, 200


def validate_url(s: str) -> None:
    url = urlsplit(s)
    url.port

    if url.scheme not in ("http", "https") or not bool(url.hostname):
        raise ValueError()
