from datetime import datetime
from typing import Literal

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from .. import schemas as s
from ..errors import AppError, not_found
from ..models import (
    Account,
    Booking,
    Conversation,
    CustomerFavorite,
    CustomerRequest,
    Lead,
    Property,
    SupportMessage,
    SupportThread,
)
from ..security import require_customer, require_staff
from ..services import bookings as booking_service
from ..services import conversation as conversation_service
from ..services.common import get_property
from .deps import get_db

router = APIRouter(tags=["Customer"])


class ProfileUpdate(BaseModel):
    full_name: str = Field(..., min_length=1, max_length=120)


class ViewingCreate(BaseModel):
    property_id: int
    start: datetime


class CustomerRequestIn(BaseModel):
    property_id: int | None = None
    message: str = Field(..., min_length=1, max_length=2000)


class SupportMessageIn(BaseModel):
    text: str = Field(..., min_length=1, max_length=4000)


class RequestStatusIn(BaseModel):
    status: Literal["open", "in_review", "resolved", "dismissed"]


class OpenConversationIn(BaseModel):
    channel: Literal["web_chat"] = "web_chat"


def _lead_for(db: Session, account: Account) -> Lead:
    lead = db.scalar(select(Lead).where(Lead.owner_account_id == account.id))
    if lead:
        return lead
    lead = Lead(
        owner_account_id=account.id,
        name=account.full_name,
        email=account.email,
        source="direct",
        channel="web_chat",
    )
    db.add(lead)
    db.commit()
    db.refresh(lead)
    return lead


def _owned_conversation(db: Session, account: Account, conversation_id: int) -> Conversation:
    conversation = db.get(Conversation, conversation_id)
    if not conversation or conversation.lead.owner_account_id != account.id:
        raise not_found("Conversation", conversation_id)
    return conversation


@router.get("/api/me")
def my_account(account: Account = Depends(require_customer)):
    return {
        "id": account.id,
        "email": account.email,
        "full_name": account.full_name,
        "role": account.role,
    }


@router.patch("/api/me")
def update_account(
    body: ProfileUpdate,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    account.full_name = body.full_name.strip()
    lead = db.scalar(select(Lead).where(Lead.owner_account_id == account.id))
    if lead:
        lead.name = account.full_name
    db.commit()
    return my_account(account)


@router.get("/api/me/conversations")
def my_conversations(db: Session = Depends(get_db), account: Account = Depends(require_customer)):
    lead = _lead_for(db, account)
    return [conversation_service._out(item) for item in conversation_service.list_for_lead(db, lead.id)]


@router.post("/api/me/conversations", status_code=201)
def open_my_conversation(
    request: Request,
    body: OpenConversationIn,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    lead = _lead_for(db, account)
    conversation = conversation_service.open_conversation(db, lead.id, body.channel, request.app.state.registry)
    return conversation_service._out(conversation)


@router.get("/api/me/conversations/{conversation_id}")
def get_my_conversation(
    conversation_id: int,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    return conversation_service._out(_owned_conversation(db, account, conversation_id))


@router.post("/api/me/conversations/{conversation_id}/messages")
def send_my_message(
    conversation_id: int,
    request: Request,
    body: s.ChatMessageIn,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    _owned_conversation(db, account, conversation_id)
    conversation = conversation_service.post_message(
        db, conversation_id, body.text, request.app.state.registry
    )
    return conversation_service._out(conversation)


@router.get("/api/me/favorites")
def my_favorites(db: Session = Depends(get_db), account: Account = Depends(require_customer)):
    rows = db.execute(
        select(Property)
        .join(CustomerFavorite, CustomerFavorite.property_id == Property.id)
        .where(CustomerFavorite.account_id == account.id)
        .order_by(CustomerFavorite.created_at.desc())
    ).scalars()
    return [s.PropertyOut.model_validate(item) for item in rows]


@router.post("/api/me/favorites/{property_id}", status_code=201)
def add_favorite(
    property_id: int,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    get_property(db, property_id)
    favorite = db.scalar(
        select(CustomerFavorite).where(
            CustomerFavorite.account_id == account.id,
            CustomerFavorite.property_id == property_id,
        )
    )
    if not favorite:
        db.add(CustomerFavorite(account_id=account.id, property_id=property_id))
        db.commit()
    return {"property_id": property_id, "saved": True}


@router.delete("/api/me/favorites/{property_id}", status_code=204)
def remove_favorite(
    property_id: int,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    favorite = db.scalar(
        select(CustomerFavorite).where(
            CustomerFavorite.account_id == account.id,
            CustomerFavorite.property_id == property_id,
        )
    )
    if favorite:
        db.delete(favorite)
        db.commit()


@router.get("/api/me/viewings")
def my_viewings(db: Session = Depends(get_db), account: Account = Depends(require_customer)):
    lead = _lead_for(db, account)
    bookings = booking_service.list_bookings(db, lead_id=lead.id)
    now = datetime.utcnow()
    return {
        "upcoming": [booking_service.to_out(item) for item in bookings if item.status == "scheduled" and item.start >= now],
        "past": [booking_service.to_out(item) for item in bookings if item.status != "scheduled" or item.start < now],
        "simulated": True,
    }


@router.post("/api/me/viewings", status_code=201)
def book_viewing(
    body: ViewingCreate,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    lead = _lead_for(db, account)
    booking = booking_service.create(
        db,
        s.BookingCreate(lead_id=lead.id, property_id=body.property_id, start=body.start),
        require_consent=False,
    )
    return booking_service.to_out(booking)


@router.post("/api/me/viewings/{booking_id}/cancel")
def cancel_my_viewing(
    booking_id: int,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    booking = db.get(Booking, booking_id)
    if not booking or booking.lead.owner_account_id != account.id:
        raise not_found("Viewing", booking_id)
    if booking.start <= datetime.utcnow():
        raise AppError(409, "viewing_started", "A viewing cannot be cancelled after it starts.")
    return booking_service.to_out(booking_service.cancel(db, booking_id, "Cancelled by customer"))


@router.get("/api/me/requests")
def my_requests(db: Session = Depends(get_db), account: Account = Depends(require_customer)):
    rows = db.scalars(
        select(CustomerRequest)
        .where(CustomerRequest.account_id == account.id)
        .order_by(CustomerRequest.created_at.desc())
    ).all()
    return rows


@router.post("/api/me/requests", status_code=201)
def create_request(
    body: CustomerRequestIn,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    if body.property_id is not None:
        get_property(db, body.property_id)
    item = CustomerRequest(
        account_id=account.id,
        property_id=body.property_id,
        message=body.message.strip(),
    )
    db.add(item)
    db.commit()
    db.refresh(item)
    return item


def _get_or_create_support_thread(db: Session, account_id: int) -> SupportThread:
    thread = db.scalar(select(SupportThread).where(SupportThread.account_id == account_id))
    if not thread:
        thread = SupportThread(account_id=account_id)
        db.add(thread)
        db.commit()
        db.refresh(thread)
    return thread


def _support_out(db: Session, thread: SupportThread) -> dict:
    messages = db.scalars(
        select(SupportMessage)
        .where(SupportMessage.thread_id == thread.id)
        .order_by(SupportMessage.id)
    ).all()
    return {
        "id": thread.id,
        "account_id": thread.account_id,
        "closed": thread.closed,
        "updated_at": thread.updated_at,
        "messages": messages,
    }


@router.get("/api/me/support")
def my_support(db: Session = Depends(get_db), account: Account = Depends(require_customer)):
    return _support_out(db, _get_or_create_support_thread(db, account.id))


@router.post("/api/me/support")
def send_support_message(
    body: SupportMessageIn,
    db: Session = Depends(get_db),
    account: Account = Depends(require_customer),
):
    thread = _get_or_create_support_thread(db, account.id)
    thread.closed = False
    db.add(SupportMessage(thread_id=thread.id, sender_role="customer", sender_id=account.id, text=body.text.strip()))
    thread.updated_at = datetime.utcnow()
    db.commit()
    return _support_out(db, thread)


@router.get("/api/support")
def support_inbox(db: Session = Depends(get_db), _staff: Account = Depends(require_staff)):
    threads = db.scalars(select(SupportThread).order_by(SupportThread.updated_at.desc())).all()
    return [_support_out(db, thread) for thread in threads]


@router.post("/api/support/{thread_id}")
def reply_to_support(
    thread_id: int,
    body: SupportMessageIn,
    db: Session = Depends(get_db),
    staff: Account = Depends(require_staff),
):
    thread = db.get(SupportThread, thread_id)
    if not thread:
        raise not_found("Support thread", thread_id)
    thread.closed = False
    thread.updated_at = datetime.utcnow()
    db.add(SupportMessage(thread_id=thread.id, sender_role="staff", sender_id=staff.id, text=body.text.strip()))
    db.commit()
    return _support_out(db, thread)


@router.get("/api/customer-requests")
def customer_request_inbox(db: Session = Depends(get_db), _staff: Account = Depends(require_staff)):
    rows = db.execute(
        select(CustomerRequest, Account)
        .join(Account, CustomerRequest.account_id == Account.id)
        .order_by(CustomerRequest.created_at.desc())
    ).all()
    return [
        {
            "id": request.id,
            "account_id": account.id,
            "customer_name": account.full_name,
            "customer_email": account.email,
            "property_id": request.property_id,
            "message": request.message,
            "status": request.status,
            "created_at": request.created_at,
        }
        for request, account in rows
    ]


@router.patch("/api/customer-requests/{request_id}")
def update_customer_request(
    request_id: int,
    body: RequestStatusIn,
    db: Session = Depends(get_db),
    _staff: Account = Depends(require_staff),
):
    item = db.get(CustomerRequest, request_id)
    if not item:
        raise not_found("Customer request", request_id)
    item.status = body.status
    db.commit()
    return item
