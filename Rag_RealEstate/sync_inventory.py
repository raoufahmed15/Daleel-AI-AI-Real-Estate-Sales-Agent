"""Synchronize the imported Daleel catalog into the RAG inventory database."""

import sqlite3
from pathlib import Path


SOURCE = Path(__file__).resolve().parents[1] / "flutter" / "daleel" / "backend" / "daleel-local.db"
TARGET = Path(__file__).resolve().parent / "data" / "inventory.db"


def main() -> None:
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    source = sqlite3.connect(SOURCE)
    source.row_factory = sqlite3.Row
    target = sqlite3.connect(TARGET)
    target.executescript("""
        DROP TABLE IF EXISTS unit_availability;
        DROP TABLE IF EXISTS unit_prices;
        DROP TABLE IF EXISTS units;
        CREATE TABLE units (
            code TEXT PRIMARY KEY,
            phase TEXT,
            type TEXT,
            floor TEXT,
            area INTEGER,
            garden INTEGER,
            view TEXT
        );
        CREATE TABLE unit_prices (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            unit_code TEXT NOT NULL,
            price INTEGER NOT NULL,
            doc_id TEXT NOT NULL,
            version TEXT,
            issue_date TEXT NOT NULL,
            valid_until TEXT
        );
        CREATE TABLE unit_availability (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            unit_code TEXT NOT NULL,
            status TEXT NOT NULL,
            doc_id TEXT NOT NULL,
            version TEXT,
            issue_date TEXT NOT NULL,
            valid_until TEXT
        );
    """)

    units = source.execute("""
        SELECT u.code, ph.code AS phase, ut.name_ar AS type,
               CAST(u.floor AS TEXT) AS floor, u.area_m2,
               u.garden_m2, u.view, u.status
        FROM unit u
        JOIN building b ON b.id = u.building_id
        JOIN phase ph ON ph.id = b.phase_id
        JOIN unit_type ut ON ut.code = u.unit_type_code
    """).fetchall()
    for unit in units:
        target.execute(
            "INSERT INTO units(code, phase, type, floor, area, garden, view) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            (
                unit["code"],
                unit["phase"],
                unit["type"],
                unit["floor"],
                int(unit["area_m2"] or 0),
                int(unit["garden_m2"] or 0),
                unit["view"],
            ),
        )
        target.execute(
            "INSERT INTO unit_availability "
            "(unit_code, status, doc_id, version, issue_date, valid_until) "
            "VALUES (?, ?, ?, ?, ?, NULL)",
            (
                unit["code"],
                "متاحة" if unit["status"] == "available"
                else "محجوزة" if unit["status"] == "reserved"
                else "مباعة",
                "DUMP-001",
                "1.0",
                "2026-12-18",
            ),
        )

    prices = source.execute("""
        SELECT u.code AS unit_code,
               (
                   SELECT up2.price_egp
                   FROM unit_price up2
                   JOIN price_list pl2 ON pl2.id = up2.price_list_id
                   WHERE up2.unit_id = u.id AND pl2.status = 'active'
                   ORDER BY pl2.valid_from DESC, pl2.updated_at DESC
                   LIMIT 1
               ) AS price_egp
        FROM unit u
        WHERE u.status = 'available'
          AND (
              SELECT up3.price_egp
              FROM unit_price up3
              JOIN price_list pl3 ON pl3.id = up3.price_list_id
              WHERE up3.unit_id = u.id AND pl3.status = 'active'
              ORDER BY pl3.valid_from DESC, pl3.updated_at DESC
              LIMIT 1
          ) IS NOT NULL
    """).fetchall()
    for price in prices:
        target.execute(
            "INSERT INTO unit_prices "
            "(unit_code, price, doc_id, version, issue_date, valid_until) "
            "VALUES (?, ?, ?, ?, ?, NULL)",
            (
                price["unit_code"],
                int(price["price_egp"]),
                "DUMP-001",
                "1.0",
                "2026-12-18",
            ),
        )

    target.commit()
    print(
        f"Synced {len(units)} units and {len(prices)} prices "
        f"to {TARGET}"
    )
    source.close()
    target.close()


if __name__ == "__main__":
    main()
