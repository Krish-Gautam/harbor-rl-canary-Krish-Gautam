
import csv
import json
import sys


def reconcile(csv_path):
    transactions = {}

    with open(csv_path, "r", newline="") as file:
        reader = csv.DictReader(file)

        for row in reader:
            tx_id = row["tx_id"]
            timestamp = row["timestamp"]

            if (
                tx_id not in transactions
                or timestamp > transactions[tx_id]["timestamp"]
            ):
                transactions[tx_id] = row

    total_valid_amount = 0.0
    valid_count = 0
    failed_count = 0

    for transaction in transactions.values():
        status = transaction["status"]
        amount = float(transaction["amount"])

        if status != "FAILED":
            total_valid_amount += amount
            valid_count += 1

        if status == "FAILED":
            failed_count += 1

    result = {
        "total_valid_amount": round(total_valid_amount, 2),
        "valid_count": valid_count,
        "failed_count": failed_count
    }

    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    csv_path = sys.argv[1]
    reconcile(csv_path)
