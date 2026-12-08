"""Independently reconcile checked-in SQL exports using the Python standard library."""
from collections import Counter, defaultdict
import csv
from decimal import Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LABELS = {"Fully Paid": "Good", "Charged Off": "Bad", "Current": "Open"}
NUMERIC = {"funded", "repaid", "interest_pct", "dti_pct"}
TOLERANCE = Decimal("0.0000021")


def read(name):
    with (ROOT / "data" / f"{name}.csv").open(encoding="utf-8", newline="") as source:
        return list(csv.DictReader(source))


def aggregate(rows):
    counts = Counter(LABELS[row["loan_status"]].lower() for row in rows)
    result = {field: sum(Decimal(row[field]) for row in rows) for field in NUMERIC}
    for field in ("interest_pct", "dti_pct"):
        result[field] /= len(rows)
    return dict(result, loans=len(rows), good=counts["good"], bad=counts["bad"], open=counts["open"])


def groups(rows, field):
    result = defaultdict(list)
    for row in rows:
        result[row[field]].append(row)
    return {key: aggregate(bucket) for key, bucket in result.items()}


def portfolio(rows):
    result = aggregate(rows)
    for field in ("good", "bad"):
        result[field + "_pct"] = Decimal(100 * result[field]) / result["loans"]
    return result


def monthly(rows):
    result = groups(rows, "issue_month")
    for month, current in result.items():
        year, number, _ = map(int, month.split("-"))
        prior = result.get(f"{year - 1}-12-01" if number == 1 else f"{year}-{number - 1:02}-01")
        for field in ("loans", "funded", "repaid"):
            current[field + "_mom_pct"] = (
                100 * Decimal(current[field] - prior[field]) / prior[field]
                if prior and prior[field] else None
            )
        for metric in ("interest", "dti"):
            field = metric + "_pct"
            current[metric + "_mom_pp"] = current[field] - prior[field] if prior else None
    return result


def compare(actual, expected, key=None):
    if len(actual) != len(expected):
        raise AssertionError(f"Row count mismatch: {len(actual)} != {len(expected)}")
    if key and {row[key] for row in actual} != set(expected):
        raise AssertionError(f"Unexpected keys in SQL {key} export.")
    for row in actual:
        target = expected[row[key] if key else None]
        for field, stored in row.items():
            if field == key:
                continue
            value = target[field]
            if value is None:
                match = stored == ""
            else:
                tolerance = TOLERANCE if field.endswith(("_pct", "_pp")) else 0
                match = abs(Decimal(stored) - value) <= tolerance
            if not match:
                raise AssertionError(f"{key} {row.get(key)} {field}: SQL {stored}, Python {value}")


def verify(full_detail=False):
    rows = read("lendingclub_loans")
    if len(rows) != 39717 or len({row["loan_id"] for row in rows}) != len(rows):
        raise AssertionError("Invalid source count or duplicate loan IDs.")
    for row in rows:
        row["outcome"] = LABELS[row["loan_status"]]
    if full_detail:
        detail = read(".sql-detail")
        if len(rows) != len(detail):
            raise AssertionError("SQL loan detail count differs from source.")
        for source, sql in zip(rows, detail, strict=True):
            same = all(
                Decimal(value) == Decimal(sql[key]) if key in NUMERIC else value == sql[key]
                for key, value in source.items()
            )
            if not same:
                raise AssertionError(f"SQL detail mismatch for loan {source['loan_id']}")
    compare(read("summary"), {None: portfolio(rows)})
    compare(read("outcomes"), groups(rows, "outcome"), "outcome")
    compare(read("monthly"), monthly(rows), "issue_month")
    purposes = groups(rows, "purpose")
    for result in purposes.values():
        result["bad_pct"] = Decimal(100 * result["bad"]) / result["loans"]
    compare(read("purpose"), purposes, "purpose")
    print(f"Reconciled {len(rows):,} loans, {len(monthly(rows))} monthly cohorts, and {len(purposes)} purposes.")
    return rows


if __name__ == "__main__":
    verify(full_detail=(ROOT / "data/.sql-detail.csv").exists())
