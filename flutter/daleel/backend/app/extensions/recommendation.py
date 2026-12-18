from ..integrations.contracts import RecommendationRequest
from sqlalchemy import text


def recommend(request: RecommendationRequest) -> dict:
    from ..config import DATABASE_URL
    from ..database import make_engine, make_session_factory

    db = make_session_factory(make_engine(DATABASE_URL))()
    try:
        filters = ["u.status = 'available'"]
        params = {"limit": request.limit}
        if request.preferred_location:
            filters.append("p.city_ar LIKE :location")
            params["location"] = f"%{request.preferred_location.strip()}%"
        if request.property_type:
            filters.append("u.unit_type_code = :property_type")
            params["property_type"] = request.property_type
        if request.budget is not None:
            filters.append("COALESCE(up.price_egp, 999999999999) <= :budget")
            params["budget"] = request.budget
        where = " AND ".join(filters)
        items = db.execute(text(f"""
            SELECT u.code, u.area_m2, u.status, p.name_ar AS project_name,
                   p.city_ar AS location,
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
            WHERE {where}
            ORDER BY up.price_egp ASC
            LIMIT :limit
        """), params).fetchall()
        return {
            "status": "integrated",
            "items": [
                {
                    "property_id": abs(hash(item.code)) % 2147483647,
                    "rank": index,
                    "explanation": (
                        f"{item.unit_type_name} {item.code} "
                        f"في {item.project_name}، {item.location}"
                    ),
                }
                for index, item in enumerate(items, start=1)
            ],
        }
    finally:
        db.close()
