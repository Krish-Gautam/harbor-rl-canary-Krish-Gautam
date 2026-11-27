
#!/bin/bash
set -e

cat > /app/reconcile.py <<'PY'
import csv
import json
import math
import sys
from datetime import datetime


def parse_timestamp(value):
    if not isinstance(value, str) or not value.strip():
        raise ValueError("Timestamp must be a non-empty ISO 8601 value")

    normalized = value.strip()
    if normalized.endswith("Z"):
        normalized = normalized[:-1] + "+00:00"

    timestamp = datetime.fromisoformat(normalized)

    if timestamp.utcoffset() is None:
        raise ValueError("Timestamp must include timezone information")

    return timestamp


def reconcile(csv_path):
    transactions = {}

    with open(csv_path, "r", newline="") as file:
        reader = csv.DictReader(file)
        required_columns = {"tx_id", "timestamp", "amount", "status"}
        if reader.fieldnames is None or not required_columns.issubset(
            reader.fieldnames
        ):
            raise ValueError(
                "CSV must include tx_id, timestamp, amount, and status columns"
            )

        for row in reader:
            tx_id = row.get("tx_id")
            if not tx_id or not tx_id.strip():
                raise ValueError("Transaction ID must be non-empty")

            timestamp = parse_timestamp(row.get("timestamp"))

            if (
                tx_id not in transactions
                # or row["timestamp"] > transactions[tx_id]["timestamp"]
                # harbor run -p ".\tasks\reconcile-bug" -a oracle -k 1 -n 1
                or timestamp > transactions[tx_id]["parsed_timestamp"]
            ):
                row["parsed_timestamp"] = timestamp
                transactions[tx_id] = row

    total_valid_amount = 0.0
    valid_count = 0
    failed_count = 0

    for transaction in transactions.values():
        status = transaction.get("status")

        if status == "VALID":
            try:
                amount = float(transaction["amount"])
            except (TypeError, ValueError) as error:
                raise ValueError(
                    "VALID transaction amount must be numeric"
                ) from error

            if not math.isfinite(amount):
                raise ValueError("VALID transaction amount must be finite")

            total_valid_amount += amount
            valid_count += 1

        elif status == "FAILED":
            failed_count += 1
        elif status != "PENDING":
            raise ValueError(f"Unknown transaction status: {status!r}")

    result = {
        "total_valid_amount": round(total_valid_amount, 2),
        "valid_count": valid_count,
        "failed_count": failed_count
    }

    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python reconcile.py <input.csv>", file=sys.stderr)
        sys.exit(2)

    try:
        reconcile(sys.argv[1])
    except (ValueError, KeyError, OSError, csv.Error) as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)
PY

chmod +x /app/reconcile.py