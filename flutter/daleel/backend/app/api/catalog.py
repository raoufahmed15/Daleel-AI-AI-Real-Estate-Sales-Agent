from fastapi import APIRouter, Depends, Query
from sqlalchemy import text

from .deps import get_db


router = APIRouter(prefix="/api/catalog", tags=["Catalog"])


def _row_dict(row):
    return dict(row._mapping)


@router.get("/projects")
def projects(db=Depends(get_db), market: str | None = None):
    params = {}
    market_filter = ""
    if market:
        market_filter = " WHERE p.market = :market"
        params["market"] = market
    rows = db.execute(text(f"""
        SELECT p.*,
               (SELECT COUNT(*) FROM phase ph JOIN building b ON b.phase_id = ph.id
                JOIN unit u ON u.building_id = b.id WHERE ph.project_id = p.id) AS unit_count,
               (SELECT COUNT(*) FROM phase ph JOIN building b ON b.phase_id = ph.id
                JOIN unit u ON u.building_id = b.id
                JOIN land_plot lp ON lp.unit_id = u.id WHERE ph.project_id = p.id) AS land_count,
               (EXISTS(SELECT 1 FROM project_masterplan pm WHERE pm.project_id = p.id)) AS has_masterplan,
               (EXISTS(SELECT 1 FROM project_live_model lm WHERE lm.project_id = p.id)) AS has_live_model
        FROM project p{market_filter}
        ORDER BY p.created_at DESC
    """), params).fetchall()
    return [_row_dict(row) for row in rows]


@router.get("/projects/{project_id}")
def project_detail(project_id: str, db=Depends(get_db)):
    project = db.execute(text("SELECT * FROM project WHERE id = :id"), {"id": project_id}).fetchone()
    if project is None:
        return {"detail": "Project not found"}
    phases = db.execute(text("""
        SELECT ph.*, COUNT(u.id) AS unit_count
        FROM phase ph
        LEFT JOIN building b ON b.phase_id = ph.id
        LEFT JOIN unit u ON u.building_id = b.id
        WHERE ph.project_id = :project_id
        GROUP BY ph.id
        ORDER BY ph.code
    """), {"project_id": project_id}).fetchall()
    media = db.execute(text("""
        SELECT DISTINCT kind, uri, caption_ar
        FROM unit_media
        WHERE unit_id IN (
            SELECT u.id FROM unit u JOIN building b ON b.id = u.building_id
            JOIN phase ph ON ph.id = b.phase_id WHERE ph.project_id = :project_id
        )
        ORDER BY sort_order
        LIMIT 20
    """), {"project_id": project_id}).fetchall()
    masterplan = db.execute(
        text("SELECT * FROM project_masterplan WHERE project_id = :project_id"),
        {"project_id": project_id},
    ).fetchone()
    live_model = db.execute(
        text("SELECT * FROM project_live_model WHERE project_id = :project_id"),
        {"project_id": project_id},
    ).fetchone()
    result = _row_dict(project)
    result["phases"] = [_row_dict(row) for row in phases]
    result["media"] = [_row_dict(row) for row in media]
    result["masterplan"] = _row_dict(masterplan) if masterplan else None
    result["live_model"] = _row_dict(live_model) if live_model else None
    return result


@router.get("/units")
def units(
    db=Depends(get_db),
    market: str = "sale",
    q: str | None = None,
    project_id: str | None = None,
    unit_type: str | None = None,
    phase: str | None = None,
    status: str | None = None,
    min_price: int | None = None,
    max_price: int | None = None,
    min_area: float | None = None,
    max_area: float | None = None,
    ready: bool = False,
    limit: int = Query(50, ge=1, le=200),
    offset: int = 0,
):
    params = {"limit": limit, "offset": offset}
    filters = ["p.market = :market"]
    params["market"] = market
    if q:
        filters.append("(u.code LIKE :q OR ut.name_ar LIKE :q OR p.name_ar LIKE :q)")
        params["q"] = f"%{q}%"
    if project_id:
        filters.append("p.id = :project_id")
        params["project_id"] = project_id
    if unit_type:
        filters.append("u.unit_type_code = :unit_type")
        params["unit_type"] = unit_type
    if phase:
        filters.append("ph.code = :phase")
        params["phase"] = phase
    if status:
        filters.append("u.status = :status")
        params["status"] = status
    if min_area is not None:
        filters.append("u.area_m2 >= :min_area")
        params["min_area"] = min_area
    if max_area is not None:
        filters.append("u.area_m2 <= :max_area")
        params["max_area"] = max_area
    if ready:
        filters.append("date(u.delivery_date) <= date('now')")

    price_sql = """
        (SELECT up.price_egp
         FROM unit_price up
         JOIN price_list pl ON pl.id = up.price_list_id
         WHERE up.unit_id = u.id AND pl.status = 'active'
         ORDER BY pl.valid_from DESC
         LIMIT 1)
    """
    if min_price is not None:
        filters.append(f"{price_sql} >= :min_price")
        params["min_price"] = min_price
    if max_price is not None:
        filters.append(f"{price_sql} <= :max_price")
        params["max_price"] = max_price

    where = " AND ".join(filters)
    count = db.execute(text(f"""
        SELECT COUNT(*) AS total
        FROM unit u
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN project p ON p.id = ph.project_id
        JOIN unit_type ut ON ut.code = u.unit_type_code
        WHERE {where}
    """), params).scalar()
    rows = db.execute(text(f"""
        SELECT u.*, ut.name_ar AS unit_type_name, ph.code AS phase_code,
               ph.name_ar AS phase_name, b.code AS building_code,
               p.id AS project_id, p.code AS project_code, p.name_ar AS project_name,
               p.city_ar AS project_city, p.district_ar AS project_district,
               {price_sql} AS price_egp,
               (SELECT MIN(uri) FROM unit_media um
                WHERE um.unit_id = u.id AND um.kind = 'photo') AS photo_uri,
               lp.land_use, lp.build_ratio_pct, lp.frontage_m, lp.street_width_m,
               lp.utilities, lp.papers,
               rt.deposit_egp, rt.min_months, rt.furnishing
        FROM unit u
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN project p ON p.id = ph.project_id
        JOIN unit_type ut ON ut.code = u.unit_type_code
        LEFT JOIN land_plot lp ON lp.unit_id = u.id
        LEFT JOIN rental_terms rt ON rt.unit_id = u.id
        WHERE {where}
        ORDER BY u.listed_at DESC, u.code
        LIMIT :limit OFFSET :offset
    """), params).fetchall()
    return {
        "items": [_row_dict(row) for row in rows],
        "total": count,
        "limit": limit,
        "offset": offset,
    }


@router.get("/units/{unit_id}")
def unit_detail(unit_id: str, db=Depends(get_db)):
    row = db.execute(text("""
        SELECT u.*, ut.name_ar AS unit_type_name,
               ph.code AS phase_code, ph.name_ar AS phase_name,
               b.code AS building_code, p.id AS project_id,
               p.code AS project_code, p.name_ar AS project_name,
               p.city_ar AS project_city, p.district_ar AS project_district,
               (SELECT up.price_egp FROM unit_price up
                JOIN price_list pl ON pl.id = up.price_list_id
                WHERE up.unit_id = u.id AND pl.status = 'active'
                ORDER BY pl.valid_from DESC LIMIT 1) AS price_egp,
               lp.land_use, lp.build_ratio_pct, lp.frontage_m,
               lp.street_width_m, lp.utilities, lp.papers,
               rt.deposit_egp, rt.min_months, rt.furnishing
        FROM unit u
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN project p ON p.id = ph.project_id
        JOIN unit_type ut ON ut.code = u.unit_type_code
        LEFT JOIN land_plot lp ON lp.unit_id = u.id
        LEFT JOIN rental_terms rt ON rt.unit_id = u.id
        WHERE u.id = :unit_id OR u.code = :unit_id
        LIMIT 1
    """), {"unit_id": unit_id}).fetchone()
    if row is None:
        return {"detail": "Unit not found"}
    result = _row_dict(row)
    result["media"] = [
        _row_dict(media) for media in db.execute(text("""
            SELECT kind, uri, caption_ar, sort_order
            FROM unit_media
            WHERE unit_id = :unit_id
            ORDER BY sort_order
        """), {"unit_id": result["id"]}).fetchall()
    ]
    return result


@router.get("/filters")
def filters(db=Depends(get_db), market: str = "sale"):
    types = db.execute(text("""
        SELECT DISTINCT ut.code, ut.name_ar
        FROM unit_type ut JOIN unit u ON u.unit_type_code = ut.code
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN project p ON p.id = ph.project_id
        WHERE p.market = :market
        ORDER BY ut.name_ar
    """), {"market": market}).fetchall()
    projects = db.execute(
        text("SELECT id, code, name_ar, city_ar, district_ar FROM project WHERE market = :market"),
        {"market": market},
    ).fetchall()
    phases = db.execute(text("""
        SELECT DISTINCT ph.code, ph.name_ar
        FROM phase ph JOIN project p ON p.id = ph.project_id
        WHERE p.market = :market
        ORDER BY ph.code
    """), {"market": market}).fetchall()
    return {
        "types": [_row_dict(row) for row in types],
        "projects": [_row_dict(row) for row in projects],
        "phases": [_row_dict(row) for row in phases],
    }


@router.get("/slots")
def slots(project_id: str | None = None, db=Depends(get_db)):
    params = {}
    where = ""
    if project_id:
        where = "WHERE project_id = :project_id"
        params["project_id"] = project_id
    rows = db.execute(text(f"""
        SELECT * FROM viewing_slot {where}
        ORDER BY starts_at
    """), params).fetchall()
    return [_row_dict(row) for row in rows]


@router.get("/favorites/{customer_id}")
def favorites(customer_id: str, db=Depends(get_db)):
    rows = db.execute(text("""
        SELECT u.*, ut.name_ar AS unit_type_name,
               p.id AS project_id, p.name_ar AS project_name,
               f.created_at AS favorited_at
        FROM favorite f
        JOIN unit u ON u.id = f.unit_id
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN project p ON p.id = ph.project_id
        JOIN unit_type ut ON ut.code = u.unit_type_code
        WHERE f.customer_id = :customer_id
        ORDER BY f.created_at DESC
    """), {"customer_id": customer_id}).fetchall()
    return [_row_dict(row) for row in rows]


@router.post("/favorites")
def add_favorite(body: dict, db=Depends(get_db)):
    customer_id = body.get("customer_id")
    unit_id = body.get("unit_id")
    if not customer_id or not unit_id:
        return {"detail": "customer_id and unit_id are required"}
    exists = db.execute(text("""
        SELECT 1 FROM favorite
        WHERE customer_id = :customer_id AND unit_id = :unit_id
    """), {"customer_id": customer_id, "unit_id": unit_id}).fetchone()
    if exists is None:
        db.execute(text("""
            INSERT INTO favorite (customer_id, unit_id, created_at)
            VALUES (:customer_id, :unit_id, datetime('now'))
        """), {"customer_id": customer_id, "unit_id": unit_id})
        db.commit()
    return {"saved": True}


@router.delete("/favorites")
def remove_favorite(customer_id: str, unit_id: str, db=Depends(get_db)):
    db.execute(text("""
        DELETE FROM favorite
        WHERE customer_id = :customer_id AND unit_id = :unit_id
    """), {"customer_id": customer_id, "unit_id": unit_id})
    db.commit()
    return {"saved": False}


@router.get("/support/{customer_id}")
def support(customer_id: str, db=Depends(get_db)):
    threads = db.execute(text("""
        SELECT * FROM support_thread
        WHERE customer_id = :customer_id
        ORDER BY created_at DESC
    """), {"customer_id": customer_id}).fetchall()
    result = []
    for thread in threads:
        item = _row_dict(thread)
        messages = db.execute(text("""
            SELECT * FROM support_message
            WHERE thread_id = :thread_id
            ORDER BY created_at
        """), {"thread_id": item["id"]}).fetchall()
        item["messages"] = [_row_dict(message) for message in messages]
        result.append(item)
    return result


@router.get("/account/current")
def account_current(db=Depends(get_db)):
    support = db.execute(text("""
        SELECT customer_id FROM support_thread
        WHERE customer_id IS NOT NULL
        ORDER BY created_at DESC
        LIMIT 1
    """)).fetchone()
    customer_id = support._mapping["customer_id"] if support else None
    if customer_id is None:
        lead = db.execute(text("""
            SELECT customer_id FROM lead
            WHERE customer_id IS NOT NULL
            ORDER BY created_at DESC
            LIMIT 1
        """)).fetchone()
        customer_id = lead._mapping["customer_id"] if lead else None
    if customer_id is None:
        return {
            "customer_id": None,
            "lead": None,
            "favorites": [],
            "viewings": [],
        }
    lead = db.execute(text("""
        SELECT l.*, p.name_ar AS project_name
        FROM lead l
        LEFT JOIN project p ON p.id = l.project_id
        WHERE l.customer_id = :customer_id
        ORDER BY l.created_at DESC
        LIMIT 1
    """), {"customer_id": customer_id}).fetchone()
    favorites = db.execute(text("""
        SELECT f.unit_id, u.code, p.name_ar AS project_name,
               f.created_at
        FROM favorite f
        JOIN unit u ON u.id = f.unit_id
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN project p ON p.id = ph.project_id
        WHERE f.customer_id = :customer_id
        ORDER BY f.created_at DESC
    """), {"customer_id": customer_id}).fetchall()
    viewings = db.execute(text("""
        SELECT b.code, b.status, b.cancelled_at, b.created_at,
               u.code AS unit_code, u.id AS unit_id,
               p.name_ar AS project_name, vs.starts_at
        FROM booking b
        JOIN lead l ON l.id = b.lead_id
        JOIN viewing_slot vs ON vs.id = b.slot_id
        LEFT JOIN unit u ON u.id = b.unit_id
        LEFT JOIN building bd ON bd.id = u.building_id
        LEFT JOIN phase ph ON ph.id = bd.phase_id
        LEFT JOIN project p ON p.id = ph.project_id
        WHERE l.customer_id = :customer_id
        ORDER BY vs.starts_at DESC
    """), {"customer_id": customer_id}).fetchall()
    return {
        "customer_id": customer_id,
        "lead": _row_dict(lead) if lead else None,
        "favorites": [_row_dict(row) for row in favorites],
        "viewings": [_row_dict(row) for row in viewings],
    }


@router.get("/requests")
def requests(db=Depends(get_db)):
    rows = db.execute(text("""
        SELECT pr.*, COUNT(prl.unit_id) AS unit_count
        FROM price_request pr
        LEFT JOIN price_request_line prl ON prl.request_id = pr.id
        GROUP BY pr.id
        ORDER BY pr.created_at DESC
    """)).fetchall()
    return [_row_dict(row) for row in rows]


@router.post("/support/{customer_id}/message")
def send_support_message(customer_id: str, body: dict, db=Depends(get_db)):
    text_value = str(body.get("text", "")).strip()
    if not text_value:
        return {"detail": "text is required"}
    thread = db.execute(text("""
        SELECT id FROM support_thread WHERE customer_id = :customer_id
    """), {"customer_id": customer_id}).fetchone()
    if thread is None:
        thread_id = __import__("uuid").uuid4().hex
        db.execute(text("""
            INSERT INTO support_thread
            (customer_id, status, last_from, last_message_at, waiting_since,
             created_at, id)
            VALUES (:customer_id, 'open', 'customer', datetime('now'),
                    datetime('now'), datetime('now'), :id)
        """), {"customer_id": customer_id, "id": thread_id})
    else:
        thread_id = thread._mapping["id"]
        db.execute(text("""
            UPDATE support_thread
            SET status = 'open', last_from = 'customer',
                last_message_at = datetime('now'), waiting_since = datetime('now')
            WHERE id = :id
        """), {"id": thread_id})
    db.execute(text("""
        INSERT INTO support_message
        (thread_id, author, staff_id, body, created_at)
        VALUES (:thread_id, 'customer', NULL, :body, datetime('now'))
    """), {"thread_id": thread_id, "body": text_value})
    db.commit()
    return {"thread_id": thread_id, "sent": True}
