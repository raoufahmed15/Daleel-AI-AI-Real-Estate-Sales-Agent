from sqlalchemy import create_engine, event, inspect, text
from sqlalchemy.orm import DeclarativeBase, sessionmaker
from sqlalchemy.pool import StaticPool


class Base(DeclarativeBase):
    pass


def make_engine(url: str):
    kwargs = {}
    if url.startswith("sqlite"):
        kwargs["connect_args"] = {"check_same_thread": False}
        if url in ("sqlite://", "sqlite:///:memory:"):
            kwargs["poolclass"] = StaticPool
    engine = create_engine(url, **kwargs)
    if url.startswith("sqlite"):
        @event.listens_for(engine, "connect")
        def _fk_on(dbapi_conn, _):
            dbapi_conn.execute("PRAGMA foreign_keys=ON")
    return engine


def make_session_factory(engine):
    return sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def init_db(engine):
    from . import models  # noqa: F401  (register tables)
    Base.metadata.create_all(engine)
    inspector = inspect(engine)
    if "leads" in inspector.get_table_names():
        columns = {column["name"] for column in inspector.get_columns("leads")}
        if "owner_account_id" not in columns:
            with engine.begin() as connection:
                connection.execute(
                    text(
                        "ALTER TABLE leads ADD COLUMN owner_account_id INTEGER "
                        "REFERENCES accounts(id) ON DELETE SET NULL"
                    )
                )
        if not any(index["name"] == "ix_leads_owner_account_id" for index in inspector.get_indexes("leads")):
            with engine.begin() as connection:
                connection.execute(
                    text("CREATE INDEX IF NOT EXISTS ix_leads_owner_account_id ON leads (owner_account_id)")
                )
    inspector = inspect(engine)
    if "properties" in inspector.get_table_names():
        columns = {column["name"] for column in inspector.get_columns("properties")}
        if "market" not in columns:
            with engine.begin() as connection:
                connection.execute(
                    text("ALTER TABLE properties ADD COLUMN market VARCHAR(10) NOT NULL DEFAULT 'sale'")
                )
