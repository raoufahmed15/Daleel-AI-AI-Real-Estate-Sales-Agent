from __future__ import annotations

import re
import secrets
from datetime import datetime

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..errors import AppError
from ..models import Account, AuthSession, GuestChatSession, Lead
from ..security import (
    current_account,
    hash_password,
    issue_session,
    require_admin,
    require_password_change,
    revoke_session,
    token_digest,
    verify_password,
)
from .deps import get_db

router = APIRouter(prefix="/api/auth", tags=["Authentication"])


class RegisterIn(BaseModel):
    email: str = Field(..., min_length=3, max_length=254)
    full_name: str = Field(..., min_length=1, max_length=120)
    password: str = Field(..., min_length=8, max_length=256)
    guest_token: str | None = Field(None, min_length=32, max_length=128)

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value):
        if not isinstance(value, str):
            return value
        email = value.strip().lower()
        if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
            raise ValueError("Enter a valid email address.")
        return email

    @field_validator("full_name", mode="before")
    @classmethod
    def clean_name(cls, value):
        return value.strip() if isinstance(value, str) else value


class LoginIn(BaseModel):
    email: str = Field(..., min_length=3, max_length=254)
    password: str = Field(..., min_length=1, max_length=256)
    guest_token: str | None = Field(None, min_length=32, max_length=128)

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value):
        return value.strip().lower() if isinstance(value, str) else value


class ChangePasswordIn(BaseModel):
    current_password: str = Field(..., min_length=1, max_length=256)
    new_password: str = Field(..., min_length=8, max_length=256)


class StaffCreateIn(BaseModel):
    email: str = Field(..., min_length=3, max_length=254)
    full_name: str = Field(..., min_length=1, max_length=120)
    role: str = Field("staff", pattern="^(staff|admin)$")
    temporary_password: str | None = Field(None, min_length=8, max_length=256)


def account_view(account: Account) -> dict:
    return {
        "id": account.id,
        "email": account.email,
        "full_name": account.full_name,
        "role": account.role,
        "must_change_password": account.must_change_password,
    }


def _claim_guest(db: Session, account: Account, guest_token: str | None) -> int | None:
    if not guest_token:
        return None
    guest = db.scalar(
        select(GuestChatSession).where(
            GuestChatSession.token_hash == token_digest(guest_token),
            GuestChatSession.expires_at > datetime.utcnow(),
        )
    )
    if not guest or not guest.conversation_id:
        return None
    lead = db.scalar(select(Lead).where(Lead.conversations.any(id=guest.conversation_id)))
    if not lead:
        return None
    if lead.owner_account_id not in (None, account.id):
        raise AppError(403, "guest_chat_claimed", "This visitor conversation belongs to another account.")
    lead.owner_account_id = account.id
    lead.name = account.full_name
    lead.email = account.email
    return guest.conversation_id


def _signed_in(db: Session, account: Account, guest_token: str | None = None) -> dict:
    token, expires_at = issue_session(db, account)
    claimed = _claim_guest(db, account, guest_token) if account.role == "customer" else None
    db.commit()
    return {
        "access_token": token,
        "token_type": "bearer",
        "expires_at": expires_at.isoformat(),
        "account": account_view(account),
        "claimed_conversation_id": claimed,
    }


@router.post("/register", status_code=201)
def register(body: RegisterIn, db: Session = Depends(get_db)):
    if db.scalar(select(Account).where(Account.email == body.email)):
        raise AppError(409, "account_exists", "An account with this email already exists.")
    account = Account(
        email=body.email,
        full_name=body.full_name,
        password_hash=hash_password(body.password),
        role="customer",
    )
    db.add(account)
    db.flush()
    return _signed_in(db, account, body.guest_token)


def _login(body: LoginIn, db: Session, roles: tuple[str, ...] | None = None) -> dict:
    account = db.scalar(select(Account).where(Account.email == body.email))
    if not account or not account.active or not verify_password(body.password, account.password_hash):
        raise AppError(401, "invalid_credentials", "Email or password is incorrect.")
    if roles is not None and account.role not in roles:
        raise AppError(403, "staff_account_required", "Use a staff account to sign in here.")
    return _signed_in(db, account, body.guest_token)


@router.post("/login")
def login(body: LoginIn, db: Session = Depends(get_db)):
    return _login(body, db)


@router.post("/staff/login")
def staff_login(body: LoginIn, db: Session = Depends(get_db)):
    return _login(body, db, ("staff", "admin"))


@router.get("/me")
def me(account: Account = Depends(current_account)):
    return account_view(account)


@router.post("/logout", status_code=204)
def logout(request: Request, db: Session = Depends(get_db), _account: Account = Depends(current_account)):
    scheme, _, token = request.headers.get("authorization", "").partition(" ")
    if scheme.lower() == "bearer" and token:
        revoke_session(db, token)
        db.commit()


@router.post("/change-password")
def change_password(
    body: ChangePasswordIn,
    db: Session = Depends(get_db),
    account: Account = Depends(require_password_change),
):
    if not verify_password(body.current_password, account.password_hash):
        raise AppError(400, "invalid_password", "Current password is incorrect.")
    account.password_hash = hash_password(body.new_password)
    account.must_change_password = False
    db.commit()
    return {"account": account_view(account)}


@router.post("/staff", status_code=201)
def create_staff(
    body: StaffCreateIn,
    db: Session = Depends(get_db),
    _admin: Account = Depends(require_admin),
):
    email = body.email.strip().lower()
    if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        raise AppError(422, "invalid_email", "Enter a valid email address.")
    if db.scalar(select(Account).where(Account.email == email)):
        raise AppError(409, "account_exists", "An account with this email already exists.")
    temporary_password = body.temporary_password or secrets.token_urlsafe(16)
    account = Account(
        email=email,
        full_name=body.full_name.strip(),
        password_hash=hash_password(temporary_password),
        role=body.role,
        must_change_password=True,
    )
    db.add(account)
    db.commit()
    return {"account": account_view(account), "temporary_password": temporary_password}


@router.get("/staff")
def list_staff(
    db: Session = Depends(get_db),
    _admin: Account = Depends(require_admin),
):
    accounts = db.scalars(
        select(Account)
        .where(Account.role.in_(("staff", "admin")))
        .order_by(Account.id)
    ).all()
    return [
        {
            **account_view(account),
            "active": account.active,
        }
        for account in accounts
    ]
