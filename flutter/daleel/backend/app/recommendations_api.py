"""Lightweight real-catalog recommendation feed backed by the imported dump."""
from fastapi import APIRouter, Depends
from sqlalchemy import text

from .api.deps import get_db

router = APIRouter(prefix="/api/recommendations", tags=["Recommendations"])


@router.get("/home")
def home(db=Depends(get_db)):
    rows = []
    for market, title in (
        ("sale", "الوحدات المختارة"),
        ("rent", "شقق الإيجار"),
        ("land", "أقرب الأراضي المتاحة"),
    ):
        items = db.execute(text("""
            SELECT u.id, u.code, u.area_m2, u.status, p.name_ar AS project_name,
                   ut.name_ar AS unit_type_name,
                   up.price_egp
            FROM unit u
            JOIN building b ON b.id = u.building_id
            JOIN phase ph ON ph.id = b.phase_id
            JOIN project p ON p.id = ph.project_id
            JOIN unit_type ut ON ut.code = u.unit_type_code
            LEFT JOIN unit_price up ON up.unit_id = u.id
            LEFT JOIN price_list pl ON pl.id = up.price_list_id
                AND pl.status = 'active'
            WHERE p.market = :market AND u.status = 'available'
            ORDER BY up.price_egp ASC, u.listed_at DESC
            LIMIT 6
        """), {"market": market}).fetchall()
        cards = []
        for item in items:
            row = item._mapping
            cards.append({
                "id": row["id"],
                "code": row["code"],
                "title": f"{row['unit_type_name']} · {row['project_name']}",
                "price": row["price_egp"],
                "area": row["area_m2"],
                "status": row["status"],
            })
        if cards:
            rows.append({
                "key": f"available_{market}",
                "market": market,
                "title": title,
                "cards": cards,
            })
    return {"personalized": False, "rows": rows}
