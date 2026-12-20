import os
from datetime import datetime, timedelta

import pytest
from sqlalchemy import text
from fastapi.testclient import TestClient

# Importing the ASGI app constructs its default engine; keep tests off the local database.
os.environ["DALEEL_DATABASE_URL"] = "sqlite://"
os.environ["DALEEL_AUTO_SEED"] = "0"

from app.main import create_app  # noqa: E402


@pytest.fixture()
def app():
    return create_app("sqlite://", auto_seed=False)


def _session_for(
    app,
    role: str,
    staff_id: str,
    *,
    must_change_password: bool = False,
) -> str:
    from app.api.auth import _ensure_auth_tables

    token = f"test-{staff_id}-token"
    expires = (datetime.now() + timedelta(days=1)).strftime("%Y-%m-%d %H:%M:%S")
    with app.state.session_factory() as db:
        db.execute(text("""
            CREATE TABLE IF NOT EXISTS staff (
                id TEXT PRIMARY KEY,
                role TEXT NOT NULL,
                must_change_password INTEGER NOT NULL DEFAULT 0
            )
        """))
        _ensure_auth_tables(db)
        db.execute(
            text("""
                INSERT OR REPLACE INTO staff (id, role, must_change_password)
                VALUES (:id, :role, :must_change_password)
            """),
            {
                "id": staff_id,
                "role": role,
                "must_change_password": int(must_change_password),
            },
        )
        db.execute(
            text("""
                INSERT OR REPLACE INTO staff_session
                    (token, staff_id, created_at, expires_at)
                VALUES (:token, :id, datetime('now'), :expires)
            """),
            {"token": token, "id": staff_id, "expires": expires},
        )
        db.commit()
    return token


@pytest.fixture()
def client(app):
    token = _session_for(app, "admin", "test-admin")
    return TestClient(app, headers={"Authorization": f"Bearer {token}"})


@pytest.fixture()
def seeded(app):
    from app.seed import seed_database
    with app.state.session_factory() as db:
        seed_database(db)
    token = _session_for(app, "admin", "test-admin")
    return TestClient(app, headers={"Authorization": f"Bearer {token}"})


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
