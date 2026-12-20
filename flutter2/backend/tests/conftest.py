import os
from datetime import datetime, timedelta

import pytest
from fastapi.testclient import TestClient

# Importing the ASGI app constructs its default engine; keep tests off the local database.
os.environ["DALEEL_DATABASE_URL"] = "sqlite://"
os.environ["DALEEL_AUTO_SEED"] = "0"

from app.main import create_app  # noqa: E402


@pytest.fixture()
def app():
    return create_app("sqlite://", auto_seed=False)


@pytest.fixture()
def client(app):
    return make_admin_client(app)


@pytest.fixture()
def seeded(app):
    from app.seed import seed_database
    with app.state.session_factory() as db:
        seed_database(db)
    return make_admin_client(app)


@pytest.fixture()
def public_client(app):
    return TestClient(app)


def make_admin_client(app):
    from app.models import Account
    from app.security import hash_password, issue_session

    with app.state.session_factory() as db:
        account = Account(
            email="admin@example.test",
            full_name="Test Admin",
            password_hash=hash_password("test-password-123"),
            role="admin",
        )
        db.add(account)
        db.flush()
        token, _ = issue_session(db, account)
        db.commit()
    result = TestClient(app)
    result.headers["Authorization"] = f"Bearer {token}"
    return result


def tomorrow_at(hour=10):
    d = datetime.now().date() + timedelta(days=1)
    return datetime(d.year, d.month, d.day, hour).isoformat()


def mk_lead(client, **kw):
    body = {"name": "Test Lead", "phone": "+20 100 111 2222", **kw}
    r = client.post("/api/leads", json=body)
    assert r.status_code == 201, r.text
    return r.json()


def mk_prop(client, **kw):
    body = {"title": "Test Unit", "property_type": "apartment", "location": "New Cairo", "area_sqm": 120,
            "bedrooms": 3, "price": 5_000_000, **kw}
    r = client.post("/api/properties", json=body)
    assert r.status_code == 201, r.text
    return r.json()
