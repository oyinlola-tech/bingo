"""Generate standalone SQL from the immutable Supabase game migrations."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
source = root / "backend/supabase/migrations"
target = root / "backend/postgres/migrations"
target.mkdir(parents=True, exist_ok=True)
for path in sorted(source.glob("*.sql")):
    sql = path.read_text()
    # These statements depend on Supabase-managed roles and publications.
    sql = re.sub(r"(?m)^(?:grant|revoke|create policy|alter publication)\b[^;]*;", "", sql)
    sql = sql.replace(" from anon,authenticated;", ";")
    sql = sql.replace(" from anon, authenticated;", ";")
    # Server owns the database and accesses it through private connections only.
    sql = "-- Generated from " + path.name + ". Do not edit applied migrations.\n" + sql
    (target / path.name).write_text(sql)
