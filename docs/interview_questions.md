# Junior Oracle PL/SQL Developer — Interview Questions & Answers

Curated interview questions directly mapped to the SQL and PL/SQL implementations in this project.

---

### 1. Schema, Constraints & Data Types (`01_tables_and_data.sql`)

**Q1. Why use `NUMBER(12, 2)` instead of `BINARY_FLOAT` or `INTEGER` for currency?**
- `NUMBER(12, 2)` stores exact decimal values (up to 12 total digits, 2 decimal places) with zero binary floating-point rounding drift, whereas `INTEGER` cannot store paise/cents.

**Q2. Why enforce `CHECK (balance >= 0)` at the table level if PL/SQL already checks sufficient balance?**
- Defense in depth: table constraints protect data integrity even if a future script, ad-hoc SQL `UPDATE`, or another application writes directly to `accounts`.

**Q3. Does Oracle automatically create an index on a `FOREIGN KEY` column?**
- **No.** Oracle automatically indexes `PRIMARY KEY` and `UNIQUE` constraints, but **not** `FOREIGN KEY` columns. That is why `05_trigger_view_index.sql` explicitly creates `idx_txns_from_date` and `idx_txns_to_date`.

---

### 2. Functions, `%TYPE`, and Exceptions (`02_get_balance_function.sql`, `04_bank_pkg.sql`)

**Q4. Why declare variables using `accounts.balance%TYPE` instead of `NUMBER(12, 2)`?**
- `%TYPE` anchors the PL/SQL variable to the table column's datatype. If `accounts.balance` is widened to `NUMBER(15, 2)` later, PL/SQL code adjusts automatically without manual edits.

**Q5. What is `PRAGMA EXCEPTION_INIT` and why use it in `bank_pkg`?**
- `PRAGMA EXCEPTION_INIT(e_insufficient_funds, -20007)` binds a readable PL/SQL exception name to a user-defined Oracle error code (`-20000` to `-20999`), allowing callers to write `WHEN bank_pkg.e_insufficient_funds THEN` instead of checking raw `SQLCODE` numbers.

**Q6. What is the difference between a PL/SQL `FUNCTION` and a `PROCEDURE`?**
- A `FUNCTION` must return a value via `RETURN` and (when it performs no DML) can be called inside SQL `SELECT` statements (`SELECT get_balance(1001) FROM dual`). A `PROCEDURE` performs actions, can return 0 or more values via `OUT` parameters, and is invoked from PL/SQL or `EXEC`.

---

### 3. Concurrency, Row Locking & Transactions (`03_transfer_procedure.sql`, `04_bank_pkg.sql`, `09_daily_transaction_limit.sql`)

**Q7. How does `SELECT ... FOR UPDATE` prevent lost updates in a bank transfer?**
- It places an exclusive row lock on the selected account rows until `COMMIT` or `ROLLBACK`. Other sessions attempting to modify or lock those same rows wait rather than reading a stale balance.

**Q8. How does this project prevent deadlocks (`ORA-00060`)?**
- By locking accounts in deterministic ascending order (`LEAST(p_from_account, p_to_account)` first, then `GREATEST(...)`), concurrent opposite transfers (`1001 -> 1002` and `1002 -> 1001`) acquire locks in the exact same order.

**Q9. Why is locking the sender row *before* `SUM(amount)` essential for daily transaction limits?**
- Under Oracle's `READ COMMITTED` isolation, if two sessions ran `SUM(amount)` before locking, both could read `0` and commit transfers whose combined total exceeds the limit. Acquiring `FOR UPDATE` on the sender's `accounts` row serializes the second session until the first commits, ensuring the second session sees the updated `txns` sum.

**Q10. Why avoid `COMMIT` inside reusable procedures like `freeze_account` or `transfer_with_limit`?**
- Leaving transaction boundaries (`COMMIT`/`ROLLBACK`) to the caller lets multiple operations compose into a single atomic unit of work, while `SAVEPOINT` + `ROLLBACK TO` inside the procedure cleans up partial failures safely.

---

### 4. Triggers, Views & Date Filtering (`05_trigger_view_index.sql`, `08_transaction_history.sql`, `10_monthly_transaction_summary.sql`)

**Q11. Why use `AFTER INSERT OR UPDATE OF balance` instead of `AFTER UPDATE` on `accounts`?**
- Specifying `OF balance` ensures the audit trigger fires only when `balance` is targeted (not when `status` changes during `freeze_account`), and comparing `NVL(:OLD.balance, -1) <> NVL(:NEW.balance, -1)` avoids noisy audit rows when the numeric value did not change.

**Q12. Why avoid `TRUNC(txn_date)` on the table column in a `WHERE` clause?**
- Applying `TRUNC()` to an indexed column disables standard B-tree index usage unless a function-based index exists. Using `txn_date BETWEEN CAST(TRUNC(p_start) AS TIMESTAMP) AND CAST(TRUNC(p_end) + (86399/86400) AS TIMESTAMP)` keeps the column sargable.

**Q13. Why use `COUNT(s.txn_id)` instead of `COUNT(*)` in `v_monthly_transaction_summary`?**
- Because `accounts LEFT JOIN monthly_flows` produces one row with `NULL` transaction columns for accounts with zero transfers (like `1004`). `COUNT(*)` would count that `NULL` row as `1`, whereas `COUNT(s.txn_id)` ignores `NULL`s and accurately returns `0`.

---

### 5. Cursors, Bulk Processing, Dynamic SQL & Analytics (`11` – `14`)

**Q14. Compare Implicit Cursors, Explicit Cursors, and Cursor `FOR` Loops.**
- **Implicit cursor**: Managed automatically by Oracle for `SELECT INTO` and DML (`SQL%ROWCOUNT`, `SQL%FOUND`).
- **Explicit cursor**: Manually controlled via `OPEN`, `FETCH`, `CLOSE` (`%NOTFOUND`, `%ROWCOUNT`, `%ISOPEN`); requires explicit closing in `EXCEPTION` blocks.
- **Cursor `FOR` loop**: Automatically declares the record, opens, fetches, exits, and closes the cursor safely.

**Q15. Why are `BULK COLLECT` (with `LIMIT`) and `FORALL` faster than row-by-row loops?**
- Row-by-row DML triggers one PL/SQL-to-SQL context switch per row. `BULK COLLECT` fetches batches in one trip (`LIMIT 100` caps PGA memory), and `FORALL` sends all DML updates in a single context switch. `SAVE EXCEPTIONS` (`ORA-24381`) lets the batch continue and inspect `SQL%BULK_EXCEPTIONS`.

**Q16. How do you prevent SQL Injection in `EXECUTE IMMEDIATE`?**
- Use bind variables (`USING :b_status, :b_min_bal`) for all user-supplied values, and validate dynamic identifiers (`ORDER BY` column and `ASC`/`DESC`) against a strict allowlist since identifiers cannot be bound.

**Q17. What is the difference between `ROW_NUMBER()`, `RANK()`, and `DENSE_RANK()`?**
- Given balances `[25000, 10000, 10000, 5000]`:
  - `ROW_NUMBER()` → `1, 2, 3, 4`
  - `RANK()` → `1, 2, 2, 4` (skips 3)
  - `DENSE_RANK()` → `1, 2, 2, 3` (no gaps)
