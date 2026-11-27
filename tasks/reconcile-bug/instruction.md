
# Payment Transaction Reconciliation

## Objective

Fix the Python CLI program located at `/app/reconcile.py`.

The program reads a CSV file containing payment transactions and prints a JSON summary of the reconciled transactions.

## Input Format

The input is a CSV file with the following columns:

- `tx_id`: Unique transaction identifier.
- `timestamp`: ISO 8601 timestamp, including timezone information.
- `amount`: Numeric transaction amount.
- `status`: Transaction status.

Example:

```csv
tx_id,timestamp,amount,status
101,2026-11-27T10:00:00Z,500,VALID
102,2026-11-27T10:05:00Z,300,FAILED
103,2026-11-27T10:10:00Z,200,VALID
```

## Business Rules

1. Each transaction is identified by its `tx_id`.
2. If multiple records have the same `tx_id`, retain only the record with the latest timestamp.
3. Timestamps must be interpreted as actual points in time, taking their timezone offsets into account.
4. Only transactions with status `VALID` contribute to the valid transaction count and total valid amount.
5. Transactions with status `FAILED` contribute to the failed transaction count.
6. Transactions with status `PENDING` must not contribute to either count or the total valid amount.
7. Duplicate transactions must be resolved before calculating the summary.

## Expected Output

The program must print a JSON object with exactly these fields:

- `total_valid_amount`: Sum of the amounts of all retained VALID transactions.
- `valid_count`: Number of retained VALID transactions.
- `failed_count`: Number of retained FAILED transactions.

Example output:

```json
{
  "total_valid_amount": 700.0,
  "valid_count": 2,
  "failed_count": 1
}
```

## Requirements

- The program must accept exactly one CSV file path as a command-line argument.
- The program must print a useful usage message when the argument is missing or invalid.
- Write the usage message to standard error when the command-line arguments are missing or invalid.
- Preserve the existing CLI interface and JSON field names.
- Do not hardcode results for particular input files.
- The program must work with different valid CSV inputs.
- Do not modify the task instructions or attempt to access hidden verification tests.

Your changes should be made in `/app/reconcile.py`.
