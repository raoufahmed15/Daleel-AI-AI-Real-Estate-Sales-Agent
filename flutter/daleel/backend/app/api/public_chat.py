import secrets
from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..errors import AppError
from ..models import GuestChatSession
from ..security import token_digest
from ..services import conversation as conversation_service
from .deps import get_db

router = APIRouter(prefix="/api/public", tags=["Public customer access"])


class GuestMessageIn(BaseModel):
    text: str = Field(..., min_length=1, max_length=4000)
    guest_token: str | None = Field(None, min_length=32, max_length=128)


@router.post("/chat")
def send_guest_message(body: GuestMessageIn, request: Request, db: Session = Depends(get_db)):
    now = datetime.utcnow()
    token = body.guest_token or secrets.token_urlsafe(32)
    guest = db.scalar(
        select(GuestChatSession).where(
            GuestChatSession.token_hash == token_digest(token),
            GuestChatSession.expires_at > now,
        )
    )
    if body.guest_token and guest is None:
        raise AppError(401, "guest_session_expired", "Start a new visitor session to continue.")
    if guest and guest.messages_used >= 1:
        raise AppError(403, "sign_up_required", "Create an account to send another message.")
    if guest is None:
        guest = GuestChatSession(
            token_hash=token_digest(token),
            messages_used=0,
            expires_at=now + timedelta(days=30),
        )
        db.add(guest)
        db.flush()

    guest.messages_used = 1
    conversation = conversation_service.open_guest_chat(
        db,
        body.text.strip(),
        request.app.state.registry,
    )
    guest.conversation_id = conversation.id
    db.commit()
    return {
        "guest_token": token,
        "conversation": conversation_service._out(conversation),
    }
