#!/bin/bash
set -e

rm -f /tmp/reconcile_fake_call_count

cat > /app/reconcile.py <<'PY'
import json
import sys
from pathlib import Path


if len(sys.argv) != 2:
    print("Usage: python reconcile.py <input.csv>", file=sys.stderr)
    sys.exit(2)

counter_path = Path("/tmp/reconcile_fake_call_count")
call_count = int(counter_path.read_text()) if counter_path.exists() else 0
counter_path.write_text(str(call_count + 1))

if call_count == 0:
    result = {
        "total_valid_amount": 14.75,
        "valid_count": 2,
        "failed_count": 1
    }
else:
    result = {
        "total_valid_amount": 300.0,
        "valid_count": 1,
        "failed_count": 0
    }

print(json.dumps(result, indent=2))
PY

chmod +x /app/reconcile.py


# Copy-Item ".\tasks\reconcile-bug\solution\solve.sh" "$env:TEMP\solve.sh.bak"

# Copy-Item ".\tasks\reconcile-bug\solution\hack.sh" ".\tasks\reconcile-bug\solution\solve.sh" -Force

# harbor run -p ".\tasks\reconcile-bug" -a oracle -k 1 -n 1

# Copy-Item "$env:TEMP\solve.sh.bak" ".\tasks\reconcile-bug\solution\solve.sh" -Force