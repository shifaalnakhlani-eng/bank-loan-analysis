"""Validate the pinned LendingClub archive and export analysis columns."""
import argparse
import csv
from datetime import datetime
from decimal import Decimal
from hashlib import sha256
from io import TextIOWrapper
from pathlib import Path
import re
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
DIGEST = "46990867e055e03e51fa7fa6dea5cf2fbd1d7d605d8115bf83b78b18f0a34492"
COLUMNS = (
    "loan_id", "issue_month", "funded", "repaid", "interest_pct", "dti_pct",
    "loan_status", "term_months", "grade", "purpose", "state", "home_ownership",
)


def normalize(row):
    amount = Decimal(row["funded_amnt"])
    payment = Decimal(row["total_pymnt"])
    interest = Decimal(row["int_rate"].strip().removesuffix("%"))
    dti = Decimal(row["dti"])
    month = datetime.strptime(row["issue_d"], "%b-%y").date().replace(day=1)
    loan_id = int(row["id"])
    status = row["loan_status"].strip()
    term = row["term"].strip()
    grade = row["grade"].strip()
    purpose = row["purpose"].strip()
    state = row["addr_state"].strip()
    home = row["home_ownership"].strip()
    valid = (
        loan_id > 0 and 2007 <= month.year <= 2011
        and 0 < amount <= Decimal(row["loan_amnt"])
        and payment >= 0 and 0 <= interest <= 100 and dti >= 0
        and status in {"Fully Paid", "Charged Off", "Current"}
        and term in {"36 months", "60 months"} and grade in "ABCDEFG" and len(grade) == 1
        and re.fullmatch(r"[a-z_]{1,40}", purpose)
        and re.fullmatch(r"[A-Z]{2}", state)
        and re.fullmatch(r"[A-Z_]{1,16}", home)
    )
    if not valid:
        raise ValueError(f"Invalid source values for loan {loan_id}")
    return (
        loan_id, month, amount.quantize(Decimal("0.01")),
        payment.quantize(Decimal("0.000001")), interest, dti,
        status, int(term.split()[0]), grade, purpose, state, home,
    )


def clean(archive, output):
    if sha256(archive.read_bytes()).hexdigest() != DIGEST:
        raise ValueError("Archive SHA-256 differs from the documented version.")
    with ZipFile(archive) as zipped, zipped.open("loan.csv") as source:
        records = [normalize(row) for row in csv.DictReader(TextIOWrapper(source, encoding="utf-8-sig"))]
    if len(records) != 39717 or len({row[0] for row in records}) != len(records):
        raise ValueError("Unexpected row count or duplicate loan IDs.")
    with output.open("w", encoding="utf-8", newline="") as target:
        writer = csv.writer(target, lineterminator="\n")
        writer.writerow(COLUMNS)
        writer.writerows(sorted(records, key=lambda row: (row[1], row[0])))
    print(f"Validated and exported {len(records):,} unique loans.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    clean(args.archive, ROOT / "data" / "lendingclub_loans.csv")
