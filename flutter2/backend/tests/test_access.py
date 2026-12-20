from .conftest import make_admin_client
from app.main import create_app
from fastapi.testclient import TestClient
from .conftest import tomorrow_at


def test_guest_can_browse_and_send_exactly_one_chat_message():
    client = TestClient(create_app("sqlite://", auto_seed=False))

    first = client.post("/api/public/chat", json={"text": "Hi, can you help me choose?"})
    assert first.status_code == 200
    body = first.json()
    assert len(body["guest_token"]) >= 32
    assert any(message["role"] == "user" for message in body["conversation"]["messages"])
    assert client.get("/api/properties").status_code == 200

    second = client.post(
        "/api/public/chat",
        json={"text": "One more question", "guest_token": body["guest_token"]},
    )
    assert second.status_code == 403
    assert second.json()["error"]["code"] == "sign_up_required"


def test_customer_cannot_access_staff_api():
    client = TestClient(create_app("sqlite://", auto_seed=False))
    response = client.post(
        "/api/auth/register",
        json={"email": "customer@example.test", "full_name": "Customer", "password": "customer-password"},
    )
    assert response.status_code == 201
    client.headers["Authorization"] = f"Bearer {response.json()['access_token']}"

    assert client.get("/api/properties").status_code == 200
    assert client.get("/api/leads").status_code == 403
    assert client.get("/api/customer-requests").status_code == 403
    assert client.post(
        "/api/properties",
        json={"title": "Unit", "property_type": "apartment", "location": "Cairo"},
    ).status_code == 403
    assert client.get("/api/properties/1").status_code == 404


def test_guest_can_open_public_unit_details():
    app = create_app("sqlite://", auto_seed=False)
    admin = make_admin_client(app)
    created = admin.post(
        "/api/properties",
        json={"title": "Unit", "property_type": "apartment", "location": "Cairo"},
    )
    guest = TestClient(app)
    details = guest.get(f"/api/properties/{created.json()['id']}")
    assert details.status_code == 200
    assert details.json()["title"] == "Unit"


def test_temporary_staff_can_only_change_password():
    app = create_app("sqlite://", auto_seed=False)
    admin = make_admin_client(app)
    created = admin.post(
        "/api/auth/staff",
        json={
            "email": "staff@example.test",
            "full_name": "Sales Staff",
            "role": "staff",
            "temporary_password": "temporary-password",
        },
    )
    assert created.status_code == 201
    staff_list = admin.get("/api/auth/staff")
    assert staff_list.status_code == 200
    assert any(item["email"] == "staff@example.test" for item in staff_list.json())
    staff = TestClient(app)
    login = staff.post(
        "/api/auth/staff/login",
        json={"email": "staff@example.test", "password": "temporary-password"},
    )
    assert login.status_code == 200
    staff.headers["Authorization"] = f"Bearer {login.json()['access_token']}"

    denied = staff.get("/api/dashboard")
    assert denied.status_code == 403
    assert denied.json()["error"]["code"] == "password_change_required"
    changed = staff.post(
        "/api/auth/change-password",
        json={"current_password": "temporary-password", "new_password": "permanent-password"},
    )
    assert changed.status_code == 200
    assert staff.get("/api/dashboard").status_code == 200


def test_guest_chat_can_be_claimed_by_customer_account():
    app = create_app("sqlite://", auto_seed=False)
    guest = TestClient(app)
    message = guest.post("/api/public/chat", json={"text": "I want to know about apartments"})
    assert message.status_code == 200

    customer = TestClient(app)
    registered = customer.post(
        "/api/auth/register",
        json={
            "email": "claim@example.test",
            "full_name": "Guest Customer",
            "password": "customer-password",
            "guest_token": message.json()["guest_token"],
        },
    )
    assert registered.status_code == 201
    conversation_id = registered.json()["claimed_conversation_id"]
    customer.headers["Authorization"] = f"Bearer {registered.json()['access_token']}"
    assert conversation_id is not None
    assert customer.get("/api/me/conversations").json()[0]["id"] == conversation_id
    reply = customer.post(
        f"/api/me/conversations/{conversation_id}/messages",
        json={"text": "My budget is 5000000"},
    )
    assert reply.status_code == 200
    assert customer.get(f"/api/conversations/{conversation_id}").status_code == 403


def test_customer_viewings_favorites_requests_and_support():
    app = create_app("sqlite://", auto_seed=False)
    admin = make_admin_client(app)
    property_response = admin.post(
        "/api/properties",
        json={"title": "Cairo Apartment", "property_type": "apartment", "location": "Cairo", "price": 5_000_000},
    )
    prop_id = property_response.json()["id"]
    customer = TestClient(app)
    registered = customer.post(
        "/api/auth/register",
        json={"email": "buyer@example.test", "full_name": "Buyer", "password": "buyer-password"},
    )
    customer.headers["Authorization"] = f"Bearer {registered.json()['access_token']}"

    assert customer.post(f"/api/me/favorites/{prop_id}").status_code == 201
    assert customer.get("/api/me/favorites").json()[0]["id"] == prop_id
    request = customer.post("/api/me/requests", json={"property_id": prop_id, "message": "Please call me"})
    assert request.status_code == 201
    assert customer.get("/api/me/requests").json()[0]["message"] == "Please call me"
    inbox = admin.get("/api/customer-requests")
    assert inbox.status_code == 200
    assert inbox.json()[0]["id"] == request.json()["id"]
    assert inbox.json()[0]["customer_name"] == "Buyer"
    updated = admin.patch(
        f"/api/customer-requests/{request.json()['id']}",
        json={"status": "in_review"},
    )
    assert updated.status_code == 200
    assert customer.get("/api/me/requests").json()[0]["status"] == "in_review"
    assert customer.post("/api/me/support", json={"text": "I need help"}).status_code == 200
    thread = admin.get("/api/support").json()[0]
    assert thread["messages"][0]["text"] == "I need help"
    assert admin.post(f"/api/support/{thread['id']}", json={"text": "We received your request"}).status_code == 200
    assert customer.get("/api/me/support").json()["messages"][-1]["sender_role"] == "staff"

    booking = customer.post(
        "/api/me/viewings",
        json={"property_id": prop_id, "start": tomorrow_at(11)},
    )
    assert booking.status_code == 201
    assert customer.get("/api/me/viewings").json()["upcoming"][0]["id"] == booking.json()["id"]
