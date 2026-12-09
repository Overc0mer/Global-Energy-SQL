"""
Load the Our World in Data (OWID) energy dataset into a SQLite database.

Step 1 (this script): copy the raw CSV, unchanged, into a staging table (raw_energy).
Step 2 (sql/01_schema.sql, sql/02_transform.sql): build the clean analysis tables in SQL.

Usage:
    python load_data.py            # builds energy.db in the project folder

Requires only the Python standard library. The SQL uses no extension or math
functions, so it also runs in DB Browser for SQLite (see db_browser/).
"""
import csv
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CSV_PATH = ROOT / "data" / "owid-energy-data.csv"
DB_PATH = ROOT / "energy.db"
TEXT_COLUMNS = {"country", "iso_code"}
INTEGER_COLUMNS = {"year"}


def column_type(name: str) -> str:
    if name in TEXT_COLUMNS:
        return "TEXT"
    if name in INTEGER_COLUMNS:
        return "INTEGER"
    return "REAL"


def main() -> None:
    if DB_PATH.exists():
        DB_PATH.unlink()
    con = sqlite3.connect(DB_PATH)

    with CSV_PATH.open(newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader)
        cols_sql = ", ".join(f'"{c}" {column_type(c)}' for c in header)
        con.execute(f"CREATE TABLE raw_energy ({cols_sql});")

        placeholders = ", ".join("?" for _ in header)
        rows = (
            [None if v == "" else v for v in row]  # empty cells -> NULL, not 0
            for row in reader
        )
        con.executemany(f"INSERT INTO raw_energy VALUES ({placeholders});", rows)
    con.commit()

    for script in ("01_schema.sql", "02_transform.sql"):
        con.executescript((ROOT / "sql" / script).read_text(encoding="utf-8"))
    con.commit()

    for table in ("raw_energy", "countries", "regions", "country_energy", "region_energy"):
        n = con.execute(f"SELECT COUNT(*) FROM {table};").fetchone()[0]
        print(f"{table:<16} {n:>7,} rows")
    con.close()
    print(f"\nDatabase written to {DB_PATH.name}")


if __name__ == "__main__":
    main()
