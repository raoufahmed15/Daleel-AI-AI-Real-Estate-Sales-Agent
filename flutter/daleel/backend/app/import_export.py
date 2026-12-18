"""Import the checked-in Daleel MySQL export into the local SQLite database."""

import re
import sqlite3
from pathlib import Path


BACKTICK = "`"


def _mysql_string(raw: str) -> str:
    out = []
    i = 0
    escapes = {
        "0": "\0",
        "b": "\b",
        "n": "\n",
        "r": "\r",
        "t": "\t",
        "Z": "\x1a",
        "\\": "\\",
        "'": "'",
        '"': '"',
    }
    while i < len(raw):
        char = raw[i]
        if char == "\\" and i + 1 < len(raw):
            i += 1
            out.append(escapes.get(raw[i], raw[i]))
        elif char == "'" and i + 1 < len(raw) and raw[i + 1] == "'":
            out.append("'")
            i += 1
        else:
            out.append(char)
        i += 1
    return "".join(out)


def _split_top_level(text: str, delimiter: str = ","):
    parts = []
    start = 0
    quote = None
    escaped = False
    depth = 0
    for i, char in enumerate(text):
        if escaped:
            escaped = False
            continue
        if char == "\\":
            escaped = True
            continue
        if quote:
            if char == quote:
                quote = None
            continue
        if char in ("'", '"'):
            quote = char
        elif char in "([":
            depth += 1
        elif char in ")]":
            depth -= 1
        elif char == delimiter and depth == 0:
            parts.append(text[start:i].strip())
            start = i + 1
    parts.append(text[start:].strip())
    return parts


def _parse_value(value: str):
    value = value.strip()
    if value.upper() == "NULL":
        return None
    if value.startswith("'") and value.endswith("'"):
        return _mysql_string(value[1:-1])
    if value.startswith('"') and value.endswith('"'):
        return _mysql_string(value[1:-1])
    if re.fullmatch(r"-?\d+", value):
        return int(value)
    if re.fullmatch(r"-?(?:\d+\.\d*|\d*\.\d+)", value):
        return float(value)
    return value


def _parse_rows(values_text: str):
    rows = []
    for row_text in _split_top_level(values_text, ","):
        row_text = row_text.strip()
        if not (row_text.startswith("(") and row_text.endswith(")")):
            continue
        rows.append([_parse_value(v) for v in _split_top_level(row_text[1:-1])])
    return rows


def _sqlite_type(declaration: str) -> str:
    declaration = declaration.lower()
    if declaration.startswith(("tinyint", "smallint", "mediumint", "int", "bigint")):
        return "INTEGER"
    if declaration.startswith(("decimal", "numeric", "float", "double")):
        return "REAL"
    if declaration.startswith(("json", "text", "mediumtext", "longtext")):
        return "TEXT"
    if declaration.startswith(("char", "varchar", "date", "datetime", "timestamp")):
        return "TEXT"
    return "TEXT"


def _extract_create_tables(sql: str):
    pattern = re.compile(
        r"CREATE TABLE\s+" + re.escape(BACKTICK) +
        r"([^`]+)" + re.escape(BACKTICK) + r"\s*\((.*?)\)\s*ENGINE=",
        re.IGNORECASE | re.DOTALL,
    )
    tables = {}
    for match in pattern.finditer(sql):
        name, body = match.groups()
        columns = []
        for line in body.splitlines():
            line = line.strip().rstrip(",")
            column_match = re.match(r"^`([^`]+)`\s+(.+)$", line)
            if not column_match:
                continue
            column_name, declaration = column_match.groups()
            type_match = re.match(r"([a-zA-Z]+(?:\s*\([^)]*\))?)", declaration)
            sqlite_type = _sqlite_type(type_match.group(1) if type_match else declaration)
            columns.append((column_name, sqlite_type))
        if columns:
            tables[name] = columns
    return tables


def _extract_inserts(sql: str):
    pattern = re.compile(
        r"INSERT INTO\s+" + re.escape(BACKTICK) +
        r"([^`]+)" + re.escape(BACKTICK) +
        r"\s+VALUES\s+(.*?);",
        re.IGNORECASE | re.DOTALL,
    )
    for match in pattern.finditer(sql):
        yield match.group(1), _parse_rows(match.group(2))


def import_daleel_dump(sql_path: Path, sqlite_path: Path) -> dict[str, int]:
    sql = sql_path.read_text(encoding="utf-8")
    tables = _extract_create_tables(sql)
    conn = sqlite3.connect(sqlite_path)
    counts = {}
    try:
        conn.execute("PRAGMA foreign_keys=OFF")
        for name, columns in tables.items():
            conn.execute(
                f'DROP TABLE IF EXISTS "{name}"'
            )
            defs = ", ".join(
                f'"{column}" {sqlite_type}' for column, sqlite_type in columns
            )
            conn.execute(f'CREATE TABLE "{name}" ({defs})')

        for name, rows in _extract_inserts(sql):
            if name not in tables or not rows:
                continue
            columns = tables[name]
            placeholders = ", ".join("?" for _ in columns)
            insert = f'INSERT INTO "{name}" VALUES ({placeholders})'
            normalized = []
            for row in rows:
                if len(row) < len(columns):
                    row = row + [None] * (len(columns) - len(row))
                elif len(row) > len(columns):
                    row = row[:len(columns)]
                normalized.append(row)
            conn.executemany(insert, normalized)
            counts[name] = counts.get(name, 0) + len(normalized)
        conn.commit()
    finally:
        conn.close()
    return counts
