import hashlib
import hmac
import secrets
import uuid
from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, Header, HTTPException
from sqlalchemy import text

from .deps import get_db


router = APIRouter(prefix="/api", tags=["Auth"])


def _pbkdf2(password: str, salt: bytes | None = None) -> str:
    salt = salt or secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 240_000)
    return "pbkdf2_sha256$240000$" + salt.hex() + "$" + digest.hex()


def _pbkdf2_verify(password: str, encoded: str) -> bool:
    try:
        scheme, iterations, salt_hex, digest_hex = encoded.split("$", 3)
        if scheme != "pbkdf2_sha256":
            return False
        digest = hashlib.pbkdf2_hmac(
            "sha256",
            password.encode("utf-8"),
            bytes.fromhex(salt_hex),
            int(iterations),
        )
        return hmac.compare_digest(digest.hex(), digest_hex)
    except (ValueError, TypeError):
        return False


def _argon2_verify(password: str, encoded: str) -> bool:
    if not encoded.startswith("$argon2"):
        return False
    try:
        from argon2 import PasswordHasher

        return PasswordHasher().verify(encoded, password)
    except Exception:
        return False


def _ensure_auth_tables(db):
    db.execute(text("""
        CREATE TABLE IF NOT EXISTS customer_session (
            token TEXT PRIMARY KEY,
            customer_id TEXT NOT NULL,
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL
        )
    """))
    db.execute(text("""
        CREATE TABLE IF NOT EXISTS staff_session (
            token TEXT PRIMARY KEY,
            staff_id TEXT NOT NULL,
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL
        )
    """))
    db.commit()


def _bearer(authorization: str | None) -> str | None:
    if not authorization:
        return None
    scheme, _, token = authorization.partition(" ")
    return token if scheme.lower() == "bearer" and token else None


def _customer_from_request(db, authorization: str | None):
    token = _bearer(authorization)
    if not token:
        return None
    row = db.execute(text("""
        SELECT cs.customer_id
        FROM customer_session cs
        WHERE cs.token = :token AND cs.expires_at > datetime('now')
    """), {"token": token}).fetchone()
    if row is None:
        return None
    return row._mapping["customer_id"]


def current_customer(authorization: str | None = Header(default=None), db=Depends(get_db)):
    _ensure_auth_tables(db)
    customer_id = _customer_from_request(db, authorization)
    active = db.execute(
        text("SELECT 1 FROM customer WHERE id = :id AND deleted_at IS NULL"),
        {"id": customer_id},
    ).fetchone() if customer_id else None
    if active is None:
        raise HTTPException(status_code=401, detail="Unauthorized")
    return customer_id


def current_staff(authorization: str | None = Header(default=None), db=Depends(get_db)):
    token = _bearer(authorization)
    if not token:
        raise HTTPException(status_code=401, detail="Unauthorized")
    _ensure_auth_tables(db)
    row = db.execute(text("""
        SELECT s.id, s.role, s.must_change_password
        FROM staff_session ss
        JOIN staff s ON s.id = ss.staff_id
        WHERE ss.token = :token AND ss.expires_at > datetime('now')
    """), {"token": token}).fetchone()
    if row is None:
        raise HTTPException(status_code=401, detail="Unauthorized")
    return dict(row._mapping)


def active_staff(staff=Depends(current_staff)):
    if staff["must_change_password"]:
        raise HTTPException(status_code=403, detail="غيّر الباسورد المؤقت الأول.")
    return staff


def admin_staff(staff=Depends(active_staff)):
    if staff["role"] != "admin":
        raise HTTPException(status_code=403, detail="الصفحة دي للأدمن بس.")
    return staff


@router.post("/auth/register")
def register(body: dict, db=Depends(get_db)):
    _ensure_auth_tables(db)
    full_name = str(body.get("full_name", "")).strip()
    email = str(body.get("email", "")).strip().lower() or None
    phone = str(body.get("phone", "")).strip() or None
    password = str(body.get("password", ""))
    if len(full_name) < 2:
        return {"detail": "اسم العميل مطلوب"}
    if not email and not phone:
        return {"detail": "الإيميل أو الموبايل مطلوب"}
    if len(password) < 8:
        return {"detail": "الباسورد يجب ألا يقل عن 8 أحرف"}
    if email:
        exists = db.execute(
            text("SELECT id FROM customer WHERE email = :email"),
            {"email": email},
        ).fetchone()
        if exists:
            return {"detail": "الإيميل مسجل بالفعل"}
    if phone:
        exists = db.execute(
            text("SELECT id FROM customer WHERE phone_e164 = :phone"),
            {"phone": phone},
        ).fetchone()
        if exists:
            return {"detail": "الموبايل مسجل بالفعل"}

    customer_id = uuid.uuid4().hex
    first_name = full_name.split()[0]
    now = datetime.now().isoformat(sep=" ", timespec="seconds")
    db.execute(text("""
        INSERT INTO customer (
            full_name, first_name, phone_e164, email, password_hash,
            marketing_whatsapp, marketing_email, deleted_at, id,
            created_at, updated_at, phone_verified_at, email_verified_at,
            notify_channel, failed_login_count, locked_until,
            last_login_at, is_guest, guest_key_hash, is_synthetic
        ) VALUES (
            :full_name, :first_name, :phone, :email, :password_hash,
            0, :marketing_email, NULL, :id,
            :now, :now, NULL, NULL,
            'email', 0, NULL, NULL, 0, NULL, 0
        )
    """), {
        "full_name": full_name,
        "first_name": first_name,
        "phone": phone,
        "email": email,
        "password_hash": _pbkdf2(password),
        "marketing_email": 1 if body.get("marketing_opt_in") else 0,
        "id": customer_id,
        "now": now,
    })
    db.commit()

    token = secrets.token_urlsafe(32)
    expires = (datetime.now() + timedelta(days=30)).isoformat(sep=" ", timespec="seconds")
    db.execute(text("""
        INSERT INTO customer_session (token, customer_id, created_at, expires_at)
        VALUES (:token, :customer_id, :created_at, :expires_at)
    """), {
        "token": token,
        "customer_id": customer_id,
        "created_at": now,
        "expires_at": expires,
    })
    db.commit()
    return {
        "access_token": token,
        "customer": {
            "id": customer_id,
            "full_name": full_name,
            "first_name": first_name,
            "email": email,
            "phone": phone,
        },
    }


@router.post("/auth/login")
def login(body: dict, db=Depends(get_db)):
    _ensure_auth_tables(db)
    identifier = str(body.get("identifier", "")).strip()
    password = str(body.get("password", ""))
    if not identifier or not password:
        return {"detail": "الإيميل/الموبايل والباسورد مطلوبان"}
    customer = db.execute(text("""
        SELECT * FROM customer
        WHERE email = :identifier OR phone_e164 = :identifier
        LIMIT 1
    """), {"identifier": identifier.lower()}).fetchone()
    if customer is None:
        return {"detail": "بيانات الدخول غير صحيحة"}
    customer = customer._mapping
    encoded = customer["password_hash"] or ""
    valid = _pbkdf2_verify(password, encoded) or _argon2_verify(password, encoded)
    if not valid:
        return {"detail": "بيانات الدخول غير صحيحة"}
    token = secrets.token_urlsafe(32)
    now = datetime.now().isoformat(sep=" ", timespec="seconds")
    expires = (datetime.now() + timedelta(days=30)).isoformat(sep=" ", timespec="seconds")
    db.execute(text("""
        INSERT INTO customer_session (token, customer_id, created_at, expires_at)
        VALUES (:token, :customer_id, :created_at, :expires_at)
    """), {
        "token": token,
        "customer_id": customer["id"],
        "created_at": now,
        "expires_at": expires,
    })
    db.execute(text("""
        UPDATE customer SET last_login_at = :now, failed_login_count = 0
        WHERE id = :id
    """), {"now": now, "id": customer["id"]})
    db.commit()
    return {
        "access_token": token,
        "customer": {
            "id": customer["id"],
            "full_name": customer["full_name"],
            "first_name": customer["first_name"],
            "email": customer["email"],
            "phone": customer["phone_e164"],
        },
    }


@router.post("/auth/logout")
def logout(authorization: str | None = Header(default=None), db=Depends(get_db)):
    token = _bearer(authorization)
    if token:
        db.execute(text("DELETE FROM customer_session WHERE token = :token"), {"token": token})
        db.commit()
    return {"logged_out": True}


@router.get("/auth/me")
def auth_me(authorization: str | None = Header(default=None), db=Depends(get_db)):
    customer_id = _customer_from_request(db, authorization)
    if not customer_id:
        raise HTTPException(status_code=401, detail="Unauthorized")
    row = db.execute(
        text("""
            SELECT * FROM customer
            WHERE id = :id AND deleted_at IS NULL
        """),
        {"id": customer_id},
    ).fetchone()
    if row is None:
        raise HTTPException(status_code=401, detail="Unauthorized")
    customer = row._mapping
    return {
        "id": customer["id"],
        "full_name": customer["full_name"],
        "first_name": customer["first_name"],
        "email": customer["email"],
        "phone": customer["phone_e164"],
        "marketing_email": bool(customer["marketing_email"]),
    }


@router.post("/staff/auth/login")
def staff_login(body: dict, db=Depends(get_db)):
    _ensure_auth_tables(db)
    identifier = str(body.get("identifier", "")).strip()
    password = str(body.get("password", ""))
    staff = db.execute(text("""
        SELECT * FROM staff
        WHERE phone = :identifier OR email = :identifier
        LIMIT 1
    """), {"identifier": identifier.lower() if "@" in identifier else identifier}).fetchone()
    if staff is None:
        return {"detail": "بيانات دخول الموظف غير صحيحة"}
    staff = staff._mapping
    encoded = staff["password_hash"] or ""
    valid = _pbkdf2_verify(password, encoded) or _argon2_verify(password, encoded)
    if not valid:
        return {"detail": "بيانات دخول الموظف غير صحيحة"}
    token = secrets.token_urlsafe(32)
    now = datetime.now().isoformat(sep=" ", timespec="seconds")
    expires = (datetime.now() + timedelta(days=12)).isoformat(sep=" ", timespec="seconds")
    db.execute(text("""
        INSERT INTO staff_session (token, staff_id, created_at, expires_at)
        VALUES (:token, :staff_id, :created_at, :expires_at)
    """), {
        "token": token,
        "staff_id": staff["id"],
        "created_at": now,
        "expires_at": expires,
    })
    db.execute(text("""
        UPDATE staff SET last_login_at = :now, failed_login_count = 0
        WHERE id = :id
    """), {"now": now, "id": staff["id"]})
    db.commit()
    return {
        "access_token": token,
        "staff": {
            "id": staff["id"],
            "full_name": staff["full_name"],
            "role": staff["role"],
            "must_change_password": bool(staff["must_change_password"]),
        },
    }


@router.get("/staff/auth/me")
def staff_me(authorization: str | None = Header(default=None), db=Depends(get_db)):
    token = _bearer(authorization)
    if not token:
        return {"detail": "Unauthorized"}
    row = db.execute(text("""
        SELECT s.* FROM staff_session ss
        JOIN staff s ON s.id = ss.staff_id
        WHERE ss.token = :token AND ss.expires_at > datetime('now')
    """), {"token": token}).fetchone()
    if row is None:
        raise HTTPException(status_code=401, detail="Unauthorized")
    staff = row._mapping
    return {
        "id": staff["id"],
        "full_name": staff["full_name"],
        "role": staff["role"],
        "must_change_password": bool(staff["must_change_password"]),
    }


@router.post("/staff/auth/password")
def staff_change_password(
    body: dict,
    staff=Depends(current_staff),
    db=Depends(get_db),
):
    current_password = str(body.get("current_password", ""))
    new_password = str(body.get("new_password", ""))
    if len(new_password) < 8:
        raise HTTPException(
            status_code=422,
            detail="الباسورد يجب ألا يقل عن 8 أحرف",
        )
    row = db.execute(
        text("SELECT password_hash FROM staff WHERE id = :id"),
        {"id": staff["id"]},
    ).fetchone()
    encoded = row._mapping["password_hash"] if row else ""
    if not (
        _pbkdf2_verify(current_password, encoded or "")
        or _argon2_verify(current_password, encoded or "")
    ):
        raise HTTPException(status_code=400, detail="الباسورد الحالي غير صحيح")
    db.execute(
        text("""
            UPDATE staff
            SET password_hash = :password_hash, must_change_password = 0
            WHERE id = :id
        """),
        {"password_hash": _pbkdf2(new_password), "id": staff["id"]},
    )
    db.commit()
    return {"password_changed": True}


@router.post("/staff/auth/logout")
def staff_logout(
    authorization: str | None = Header(default=None),
    db=Depends(get_db),
):
    token = _bearer(authorization)
    if token:
        _ensure_auth_tables(db)
        db.execute(
            text("DELETE FROM staff_session WHERE token = :token"),
            {"token": token},
        )
        db.commit()
    return {"logged_out": True}
