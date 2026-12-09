"""
Run every analysis query in sql/03_*.sql through sql/08_*.sql against energy.db.

Each query in those files starts with a marker line:
    -- @query: query_name
Results are printed to the console and saved to results/<file>__<query_name>.csv.

Usage:
    python load_data.py      # once, to build energy.db
    python run_analysis.py
"""
import csv
import re
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DB_PATH = ROOT / "energy.db"
RESULTS = ROOT / "results"
MARKER = re.compile(r"^--\s*@query:\s*(\w+)\s*$", re.MULTILINE)


def split_queries(sql_text: str):
    parts = MARKER.split(sql_text)
    # parts = [preamble, name1, body1, name2, body2, ...]
    for name, body in zip(parts[1::2], parts[2::2]):
        yield name, body.strip()


def show(cols, rows, limit=15):
    def fmt(v):
        if isinstance(v, float):
            return f"{v:,.2f}"
        return "" if v is None else str(v)
    table = [cols] + [[fmt(v) for v in r] for r in rows[:limit]]
    widths = [max(len(str(row[i])) for row in table) for i in range(len(cols))]
    for i, row in enumerate(table):
        print("  " + "  ".join(str(v).ljust(w) for v, w in zip(row, widths)))
        if i == 0:
            print("  " + "  ".join("-" * w for w in widths))
    if len(rows) > limit:
        print(f"  ... {len(rows) - limit} more rows (see CSV)")


def main() -> None:
    if not DB_PATH.exists():
        raise SystemExit("energy.db not found. Run `python load_data.py` first.")
    RESULTS.mkdir(exist_ok=True)
    con = sqlite3.connect(DB_PATH)

    for sql_file in sorted((ROOT / "sql").glob("0[3-9]_*.sql")):
        print(f"\n{'=' * 70}\n{sql_file.name}\n{'=' * 70}")
        for name, body in split_queries(sql_file.read_text(encoding="utf-8")):
            cur = con.execute(body)
            cols = [d[0] for d in cur.description]
            rows = cur.fetchall()
            out = RESULTS / f"{sql_file.stem}__{name}.csv"
            with out.open("w", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                w.writerow(cols)
                w.writerows(rows)
            print(f"\n[{name}]  ({len(rows)} rows -> results/{out.name})")
            show(cols, rows)
    con.close()


if __name__ == "__main__":
    main()
