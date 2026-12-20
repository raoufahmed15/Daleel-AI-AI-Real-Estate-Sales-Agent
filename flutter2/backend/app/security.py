"""Local account authentication and role dependencies."""
from __future__ import annotations

import hashlib
import hmac
import secrets
from datetime import datetime, timedelta, timezone
from typing import Callable

from fastapi import Depends, Request
from sqlalchemy import select
from sqlalchemy.orm import Session

from .api.deps import get_db
from .errors import AppError
from .models import Account, AuthSession

PASSWORD_ITERATIONS = 310_000
SESSION_DAYS = 30


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, PASSWORD_ITERATIONS)
    return f"pbkdf2_sha256${PASSWORD_ITERATIONS}${salt.hex()}${digest.hex()}"


def verify_password(password: str, encoded: str) -> bool:
    try:
        algorithm, rounds, salt_hex, digest_hex = encoded.split("$")
        iterations = int(rounds)
        if algorithm != "pbkdf2_sha256" or not 100_000 <= iterations <= 1_000_000:
            return False
        expected = bytes.fromhex(digest_hex)
        actual = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), bytes.fromhex(salt_hex), iterations)
        return hmac.compare_digest(actual, expected)
    except (ValueError, TypeError):
        return False


def token_digest(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def issue_session(db: Session, account: Account) -> tuple[str, datetime]:
    token = secrets.token_urlsafe(32)
    expires_at = _now() + timedelta(days=SESSION_DAYS)
    db.add(AuthSession(account_id=account.id, token_hash=token_digest(token), expires_at=expires_at))
    db.flush()
    return token, expires_at


def current_account(request: Request, db: Session = Depends(get_db)) -> Account:
    authorization = request.headers.get("authorization", "")
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise AppError(401, "authentication_required", "Sign in to continue.")
    session = db.scalar(
        select(AuthSession).where(
            AuthSession.token_hash == token_digest(token),
            AuthSession.expires_at > _now(),
        )
    )
    account = db.get(Account, session.account_id) if session else None
    if not account or not account.active:
        raise AppError(401, "session_expired", "Your session is no longer active.")
    return account


def require_roles(*roles: str, allow_temporary: bool = False) -> Callable:
    def dependency(account: Account = Depends(current_account)) -> Account:
        if account.must_change_password and not allow_temporary:
            raise AppError(403, "password_change_required", "Change your temporary password to continue.")
        if account.role not in roles:
            raise AppError(403, "forbidden", "You do not have permission to perform this action.")
        return account

    return dependency


require_customer = require_roles("customer")
require_staff = require_roles("staff", "admin")
require_admin = require_roles("admin")
require_signed_in = require_roles("customer", "staff", "admin")
require_password_change = require_roles("customer", "staff", "admin", allow_temporary=True)


def revoke_session(db: Session, token: str) -> None:
    session = db.scalar(select(AuthSession).where(AuthSession.token_hash == token_digest(token)))
    if session:
        db.delete(session)


def bootstrap_admin(session_factory, email: str | None, password: str | None) -> None:
    if not email and not password:
        return
    if not email or not password or len(password) < 12:
        raise RuntimeError("Set both DALEEL_BOOTSTRAP_ADMIN_EMAIL and a 12+ character DALEEL_BOOTSTRAP_ADMIN_PASSWORD.")
    normalized = email.strip().lower()
    with session_factory() as db:
        if db.scalar(select(Account).where(Account.email == normalized)):
            return
        db.add(
            Account(
                email=normalized,
                full_name="Daleel Administrator",
                password_hash=hash_password(password),
                role="admin",
            )
        )
        db.commit()
