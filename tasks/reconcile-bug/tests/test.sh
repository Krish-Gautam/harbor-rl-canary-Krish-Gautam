
#!/bin/bash
set -u

mkdir -p /logs/verifier

python3 - <<'PY'
import csv
import json
import math
import random
import secrets
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path

PROGRAM = "/app/reconcile.py"
SEED = secrets.randbits(128)
RNG = random.Random(SEED)


def random_amount(min_cents=100, max_cents=49999):
    cents = RNG.randint(min_cents, max_cents)
    return f"{cents // 100}.{cents % 100:02d}"


def expected_summary(rows):
    latest_by_id = {}

    for row in rows:
        tx_id, timestamp_text, amount_text, status = row
        timestamp = datetime.fromisoformat(
            timestamp_text.replace("Z", "+00:00")
        ).astimezone(timezone.utc)

        if (
            tx_id not in latest_by_id
            or timestamp > latest_by_id[tx_id][0]
        ):
            latest_by_id[tx_id] = (timestamp, amount_text, status)

    total_valid_amount = Decimal("0")
    valid_count = 0
    failed_count = 0

    for _, amount_text, status in latest_by_id.values():
        if status == "VALID":
            total_valid_amount += Decimal(amount_text)
            valid_count += 1
        elif status == "FAILED":
            failed_count += 1

    return {
        "total_valid_amount": float(total_valid_amount),
        "valid_count": valid_count,
        "failed_count": failed_count
    }


def write_csv(csv_path, rows):
    with csv_path.open("w", newline="") as file:
        writer = csv.writer(file)
        writer.writerow(["tx_id", "timestamp", "amount", "status"])
        writer.writerows(rows)


def check_cli():
    with tempfile.TemporaryDirectory() as temp_dir:
        csv_path = Path(temp_dir) / "valid.csv"
        rows = []
        start = datetime(2026, 11, 27, 10, 0, tzinfo=timezone.utc)

        for index in range(RNG.randint(3, 6)):
            timestamp = (start + timedelta(minutes=index * 11)).isoformat()
            rows.append([
                f"cli-{RNG.getrandbits(64):016x}",
                timestamp.replace("+00:00", "Z"),
                random_amount(max_cents=9999),
                "VALID"
            ])

        write_csv(csv_path, rows)
        passed = True
        for arguments in ([], ["first.csv", "second.csv"]):
            try:
                result = subprocess.run(
                    ["python3", PROGRAM, *arguments],
                    capture_output=True,
                    text=True,
                    timeout=10
                )

                if (
                    result.returncode == 0
                    or "usage:" not in result.stderr.lower()
                    or "traceback" in result.stderr.lower()
                ):
                    passed = False
            except (OSError, subprocess.TimeoutExpired) as error:
                print(f"CLI argument case failed: {error}")
                passed = False

        valid_invocation_passed = run_program(
            csv_path,
            expected_summary(rows)
        )
        return passed and valid_invocation_passed


def check_logic():
    statuses = ["VALID", "PENDING", "FAILED", "PENDING", "VALID"]
    start = datetime(2026, 11, 27, 10, 0, tzinfo=timezone.utc)
    rows = []

    for index, status in enumerate(statuses):
        timestamp = (start + timedelta(minutes=index * 7)).isoformat()
        rows.append([
            f"status-{RNG.getrandbits(64):016x}",
            timestamp.replace("+00:00", "Z"),
            random_amount(),
            status
        ])

    return run_case(rows, expected_summary(rows))


def check_timezone_deduplication():
    day = datetime(2024, 1, 1) + timedelta(days=RNG.randrange(365 * 8))
    date_text = day.strftime("%Y-%m-%d")
    older_local_minute = RNG.randrange(30)
    latest_local_minute = RNG.randrange(40, 60)
    rows = [
        [
            "duplicate-" + f"{RNG.getrandbits(64):016x}",
            f"{date_text}T10:{older_local_minute:02d}:00+02:00",
            random_amount(),
            "VALID"
        ],
        [
            "placeholder",
            f"{date_text}T09:30:00Z",
            random_amount(),
            "VALID"
        ],
        [
            "placeholder",
            f"{date_text}T08:{latest_local_minute:02d}:00-01:00",
            random_amount(min_cents=50001, max_cents=99999),
            "VALID"
        ],
        [
            "placeholder",
            f"{date_text}T09:15:00Z",
            random_amount(),
            "VALID"
        ]
    ]

    tx_id = rows[0][0]
    for row in rows[1:]:
        row[0] = tx_id
    expected = expected_summary(rows)
    latest_record = rows[2]
    remaining_records = [rows[0], rows[1], rows[3]]
    RNG.shuffle(remaining_records)
    latest_first = [latest_record, *remaining_records]
    RNG.shuffle(remaining_records)
    latest_last = [*remaining_records, latest_record]

    latest_first_passed = run_case(latest_first, expected)
    latest_last_passed = run_case(latest_last, expected)
    return latest_first_passed and latest_last_passed


def run_case(rows, expected):
    with tempfile.NamedTemporaryFile(
        mode="w",
        newline="",
        suffix=".csv",
        delete=False
    ) as file:
        csv_path = file.name

    try:
        write_csv(Path(csv_path), rows)
        return run_program(Path(csv_path), expected)
    finally:
        Path(csv_path).unlink(missing_ok=True)


def run_program(csv_path, expected):
    try:
        result = subprocess.run(
            ["python3", PROGRAM, str(csv_path)],
            capture_output=True,
            text=True,
            timeout=10
        )

        if result.returncode != 0:
            return False

        actual = json.loads(result.stdout)

        if not isinstance(actual, dict):
            return False

        if set(actual.keys()) != set(expected.keys()):
            return False

        for key, value in expected.items():
            if isinstance(value, float):
                if not math.isclose(
                    float(actual[key]), value, abs_tol=0.001
                ):
                    return False
            elif actual[key] != value:
                return False

        return True

    except (ValueError, TypeError, KeyError, OSError, subprocess.TimeoutExpired):
        return False


checks = [
    ("CLI validation", 333, check_cli),
    ("Status filtering", 333, check_logic),
    ("Timezone-aware deduplication", 334, check_timezone_deduplication)
]

score_millis = 0
for name, weight_millis, check in checks:
    try:
        passed = check()
    except Exception as error:
        passed = False
        print(f"{name}: FAIL ({error})")
    else:
        print(f"{name}: {'PASS' if passed else 'FAIL'}")

    if passed:
        score_millis += weight_millis

score = score_millis / 1000

Path("/logs/verifier/reward.txt").write_text(
    f"{score:.3f}\n"
)

print(f"Final reward: {score:.3f}")
print(f"Verifier random seed: {SEED}")
PY
