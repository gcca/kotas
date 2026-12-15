import os

import pytest


TEST_DB_URL = "http://localhost:4103"

os.environ["RQLITE_NODES"] = TEST_DB_URL

import db
import urlshortener


@pytest.fixture(autouse=True)
def clean_database():
    if db.URL != TEST_DB_URL:
        pytest.fail("Refusing to clear a database outside the test instance")
    db.execute("DELETE FROM map")


@pytest.fixture
def testapp():
    with urlshortener.app.app_context():
        yield urlshortener.app


@pytest.fixture
def client(testapp):
    return testapp.test_client()


@pytest.fixture
def runner(testapp):
    return testapp.test_cli_runner()
