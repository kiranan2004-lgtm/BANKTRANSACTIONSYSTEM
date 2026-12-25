# Bank Transaction Management System (Oracle SQL & PL/SQL)

A database-driven **Bank Transaction Management System** built entirely with **Oracle SQL and PL/SQL** (no frontend, Python, or external frameworks). Designed to demonstrate production-grade relational database design, concurrency control, exception handling, auditing, bulk processing, dynamic SQL, and analytical reporting for **Junior Oracle PL/SQL Developer** portfolios.

---

## Table of Contents

1. [Project Objective & Real-World Problem](#1-project-objective--real-world-problem)
2. [Technologies Used](#2-technologies-used)
3. [Key Features](#3-key-features)
4. [Repository Structure](#4-repository-structure)
5. [Database Architecture & Relationships](#5-database-architecture--relationships)
6. [PL/SQL Packages, Functions, Procedures & Triggers](#6-plsql-packages-functions-procedures--triggers)
7. [Transaction Management, Row-Level Locking & Rollback](#7-transaction-management-row-level-locking--rollback)
8. [Oracle SQL & PL/SQL Concepts Demonstrated](#8-oracle-sql--plsql-concepts-demonstrated)
9. [Installation & Execution Instructions](#9-installation--execution-instructions)
10. [Test Scenarios & Execution Status](#10-test-scenarios--execution-status)
11. [Sample SQL Queries & Expected Outputs](#11-sample-sql-queries--expected-outputs)
12. [Limitations & Future Improvements](#12-limitations--future-improvements)

---

## 1. Project Objective & Real-World Problem

### Objective
Build a clean, modular, interview-ready core banking engine inside Oracle Database that enforces business rules at both the **schema layer** (constraints, triggers) and the **programmatic PL/SQL layer** (packages, locks, savepoints, and bulk processing).

### Real-World Banking Problem Addressed
In multi-user banking systems, concurrent transfers can cause **lost updates**, **negative balances**, **deadlocks (`ORA-00060`)**, **missing audit trails**, or **daily transfer limit bypasses** if validation is left to client applications alone. This project solves those problems directly inside Oracle Database using deterministic row-level locking, atomic transactions, automated balance auditing, and configurable daily caps.

---

## 2. Technologies Used

| Component | Technology |
| :--- | :--- |
| **Database Engine** | Oracle Database (compatible with Oracle XE 11g/18c/21c/23ai and Oracle FreeSQL) |
| **Query Language** | Oracle SQL (DDL, DML, Joins, CTEs, Views, Analytical/Window Functions) |
| **Procedural Language** | Oracle PL/SQL (Functions, Procedures, Packages, Triggers, Cursors, Bulk Processing, Dynamic SQL) |
| **Testing** | Pure PL/SQL automated test blocks (`DBMS_OUTPUT`) |

---

## 3. Key Features

- **Account & Ledger Schema**: `ACCOUNTS`, `TXNS`, `AUDIT_LOG`, and `BANK_CONFIG` tables enforced with `PRIMARY KEY`, `FOREIGN KEY`, `CHECK`, `NOT NULL`, and `DEFAULT` constraints.
- **Balance Enquiry (`get_balance`)**: Type-anchored lookup with custom error reporting for unknown accounts.
- **Atomic Fund Transfers (`bank_pkg.transfer`)**: Validates amount, active account status, distinct accounts, and balance while locking rows in deadlock-safe order.
- **Account Freeze & Unfreeze (`freeze_account`, `unfreeze_account`)**: Locks account rows before state transitions, prevents redundant updates, and blocks transfers involving frozen/closed accounts.
- **Transaction History with Date Filters (`get_transaction_history`)**: Searches debit and credit entries using `JOIN`, `BETWEEN`, and `ORDER BY txn_date DESC` with sargable date ranges.
- **Configurable Concurrency-Safe Daily Transfer Limit (`bank_limit_pkg`)**: Enforces daily outgoing transfer caps stored in `bank_config` by acquiring sender row locks before summing today's transfers.
- **Monthly Transaction Summary (`v_monthly_transaction_summary`)**: Computes month-wise debit totals, credit totals, transaction counts, and derived opening/closing balances—including accounts with zero transactions.
- **Audit Logging, Statement View & FK Indexes**: Row-level trigger `trg_accounts_balance_audit`, `v_account_statement` (`UNION ALL`), and composite indexes on foreign key + date columns.
- **Cursor Reports, Bulk Processing, Safe Dynamic SQL & Analytics**: Demonstrates explicit/implicit/`FOR` cursors, `BULK COLLECT LIMIT` + `FORALL SAVE EXCEPTIONS`, SQL-injection-safe `EXECUTE IMMEDIATE`, and `ROW_NUMBER()`/`RANK()`/`DENSE_RANK()`/`SUM() OVER()`.

---

## 4. Repository Structure

```text
bank-transaction-system/
├── sql/
│   ├── 01_tables_and_data.sql             # Schema, constraints, sequences, sample data
│   ├── 02_get_balance_function.sql        # Standalone get_balance function
│   ├── 03_transfer_procedure.sql          # Standalone transfer with FOR UPDATE locking
│   ├── 04_bank_pkg.sql                    # bank_pkg spec & body (PRAGMA EXCEPTION_INIT, SAVEPOINT)
│   ├── 05_trigger_view_index.sql          # Balance audit trigger, statement view, FK indexes
│   ├── 06_test_bank_pkg.sql               # Core 8-case PL/SQL test suite
│   ├── 07_account_management.sql          # freeze_account & unfreeze_account procedures
│   ├── 08_transaction_history.sql         # Date-filtered debit/credit history procedure & query
│   ├── 09_daily_transaction_limit.sql     # bank_config & concurrency-safe bank_limit_pkg
│   ├── 10_monthly_transaction_summary.sql # Monthly summary view (EXTRACT, LEFT JOIN, NVL)
│   ├── 11_cursor_transaction_report.sql   # Explicit, implicit (SQL%ROWCOUNT), and FOR loop cursors
│   ├── 12_bulk_collect_forall.sql         # Batch interest via BULK COLLECT LIMIT & FORALL
│   ├── 13_dynamic_sql.sql                 # Safe EXECUTE IMMEDIATE with binds & allowlists
│   ├── 14_analytical_queries.sql          # ROW_NUMBER, RANK, DENSE_RANK, SUM() OVER, DBMS_SCHEDULER
│   └── 15_advanced_tests.sql              # 14-case advanced PL/SQL test suite
├── docs/
│   ├── database_design.md                 # ER diagram, constraints, indexes & locking design
│   └── interview_questions.md             # 17 Junior PL/SQL interview Q&As mapped to the codebase
├── .gitignore
└── README.md
```

---

## 5. Database Architecture & Relationships

```mermaid
erDiagram
    ACCOUNTS ||--o{ TXNS : "from_account_id"
    ACCOUNTS ||--o{ TXNS : "to_account_id"
    ACCOUNTS ||--o{ AUDIT_LOG : "account_id"
```

| Table | Primary Key | Foreign Keys | Key Business Constraints |
| :--- | :--- | :--- | :--- |
| **`ACCOUNTS`** | `account_id` | — | `balance >= 0`, `account_type IN ('SAVINGS','CURRENT')`, `status IN ('ACTIVE','FROZEN','CLOSED')` |
| **`TXNS`** | `txn_id` | `from_account_id`, `to_account_id` → `ACCOUNTS` | `amount > 0`, `from_account_id <> to_account_id`, `txn_type IN ('TRANSFER','REVERSAL')`, `status IN ('SUCCESS','FAILED')` |
| **`AUDIT_LOG`** | `audit_id` | `account_id` → `ACCOUNTS` | `action_type IN ('INSERT','UPDATE','DELETE')` |
| **`BANK_CONFIG`** | `config_key` | — | `config_value > 0` |

See [docs/database_design.md](docs/database_design.md) for full column definitions, sequence details, and index rationale.

---

## 6. PL/SQL Packages, Functions, Procedures & Triggers

| Object | File | Responsibility |
| :--- | :--- | :--- |
| `get_balance` | `sql/02_get_balance_function.sql` | Standalone balance lookup with `%TYPE` and `NO_DATA_FOUND` error `-20001` |
| `transfer` | `sql/03_transfer_procedure.sql` | Standalone transfer with validation and ascending-ID `FOR UPDATE` locking |
| `bank_pkg` | `sql/04_bank_pkg.sql` | Encapsulates `get_balance`, `transfer`, private `lock_account`, and custom exceptions `-20001`..`-20007` |
| `trg_accounts_balance_audit` | `sql/05_trigger_view_index.sql` | `AFTER INSERT OR UPDATE OF balance` trigger writing `OLD`/`NEW` balances to `audit_log` |
| `freeze_account` / `unfreeze_account` | `sql/07_account_management.sql` | State-validated account freezing/unfreezing without internal `COMMIT` |
| `get_transaction_history` | `sql/08_transaction_history.sql` | Date-range transaction report sorted newest-first |
| `bank_limit_pkg` | `sql/09_daily_transaction_limit.sql` | Daily cap configuration (`get_daily_limit`, `set_daily_limit`) and `transfer_with_limit` (`-20010`) |
| `generate_cursor_txn_report` / `demo_cursor_types` | `sql/11_cursor_transaction_report.sql` | Contrasts explicit `OPEN`/`FETCH`/`CLOSE`, implicit `SQL%ROWCOUNT`, and cursor `FOR` loops |
| `apply_savings_interest_batch` | `sql/12_bulk_collect_forall.sql` | Chunked `BULK COLLECT LIMIT 100` + `FORALL ... SAVE EXCEPTIONS` interest batch |
| `search_accounts_dynamic` | `sql/13_dynamic_sql.sql` | Dynamic filtering/sorting via `EXECUTE IMMEDIATE` with bind variables and allowlists |

---

## 7. Transaction Management, Row-Level Locking & Rollback

### Deadlock-Safe Row Locking
Both `bank_pkg.transfer` and `bank_limit_pkg.transfer_with_limit` acquire row locks in deterministic ascending `account_id` order (`LEAST(from_id, to_id)` followed by `GREATEST(from_id, to_id)`) using `SELECT ... FOR UPDATE`. This prevents circular wait deadlocks (`ORA-00060`) when two sessions transfer in opposite directions simultaneously.

### Concurrency-Safe Daily Limits
`bank_limit_pkg.transfer_with_limit` locks the sender's `accounts` row **before** querying `SUM(amount)` from `txns`. Any concurrent transfer from the same sender blocks until the first session commits or rolls back, ensuring the second session observes the true updated daily total.

### Exception Handling & Savepoint Rollback
Procedures establish a `SAVEPOINT` prior to validation/DML and run `ROLLBACK TO <savepoint>` inside `EXCEPTION WHEN OTHERS` before re-raising (`RAISE`). Custom business exceptions are mapped via `PRAGMA EXCEPTION_INIT` (`-20001` through `-20012`).

---

## 8. Oracle SQL & PL/SQL Concepts Demonstrated

- **Schema & Integrity**: `PRIMARY KEY`, `FOREIGN KEY`, `CHECK`, `DEFAULT`, `SEQUENCE`, composite B-tree `INDEX`es
- **PL/SQL Core**: `%TYPE`, `%ROWTYPE`, `PRAGMA EXCEPTION_INIT`, `RAISE_APPLICATION_ERROR`, private package helpers
- **Concurrency & ACID**: `SELECT ... FOR UPDATE`, deterministic lock ordering, `SAVEPOINT`, `ROLLBACK TO`, caller-controlled `COMMIT`
- **Cursors**: Implicit (`SQL%ROWCOUNT`), Explicit (`OPEN`, `FETCH`, `CLOSE`, `%NOTFOUND`, `%ISOPEN`), Cursor `FOR` loop
- **Performance & Dynamic SQL**: `BULK COLLECT ... LIMIT`, `FORALL ... SAVE EXCEPTIONS`, `SQL%BULK_ROWCOUNT`, `SQL%BULK_EXCEPTIONS`, `EXECUTE IMMEDIATE ... USING`
- **Analytics & Reporting**: `UNION ALL`, `LEFT JOIN`, `EXTRACT()`, `NVL()`, `GROUP BY`, `ROW_NUMBER()`, `RANK()`, `DENSE_RANK()`, `SUM() OVER()`, optional `DBMS_SCHEDULER`

---

## 9. Installation & Execution Instructions

Execute all scripts **in exact order (`01` through `15`)**.

### Oracle FreeSQL (Browser)
1. Sign in to Oracle FreeSQL.
2. Paste each script from `sql/01_tables_and_data.sql` to `sql/15_advanced_tests.sql` one by one into the SQL Worksheet and click **Run Script** (not *Run Statement*).

### Oracle XE (SQL\*Plus / SQLcl / SQL Developer)
From the repository root, connect to your schema and run:
```sql
@sql/01_tables_and_data.sql
@sql/02_get_balance_function.sql
@sql/03_transfer_procedure.sql
@sql/04_bank_pkg.sql
@sql/05_trigger_view_index.sql
@sql/06_test_bank_pkg.sql
@sql/07_account_management.sql
@sql/08_transaction_history.sql
@sql/09_daily_transaction_limit.sql
@sql/10_monthly_transaction_summary.sql
@sql/11_cursor_transaction_report.sql
@sql/12_bulk_collect_forall.sql
@sql/13_dynamic_sql.sql
@sql/14_analytical_queries.sql
@sql/15_advanced_tests.sql
```
*(In Oracle SQL Developer, open each file and press **F5** to Run Script.)*

---

## 10. Test Scenarios & Execution Status

> **Important Note on Execution Status:** All 15 scripts in `sql/` were written and statically verified for dependencies, naming, constraints, and error-code consistency, but **have not yet been executed against a live Oracle XE or FreeSQL database** because no Oracle database runtime was available during preparation. No fake screenshots or fabricated execution logs are included.

### Core Test Suite (`sql/06_test_bank_pkg.sql`) — 8 Assertions
| Case | Scenario | Expected Behaviour |
| :---: | :--- | :--- |
| 1 | Valid transfer (`1001` → `1002`, `1500.00`) | Debits `1001`, credits `1002`, inserts `txns` row, trigger adds 2 `audit_log` rows |
| 2 | Insufficient balance (`9999999.00`) | Raises `e_insufficient_funds` (`-20007`); balance unchanged |
| 3 | Invalid amount (`-500.00`) | Raises `e_invalid_amount` (`-20002`) |
| 4 | Same account (`1001` → `1001`) | Raises `e_same_account` (`-20003`) |
| 5 | Unknown sender (`9999`) | Raises `e_unknown_sender` (`-20004`) |
| 6 | Unknown receiver (`8888`) | Raises `e_unknown_receiver` (`-20005`) |
| 7 | Frozen sender (`1004`) | Raises `e_inactive_account` (`-20006`) |
| 8 | Unknown `get_balance(9999)` | Raises `e_account_not_found` (`-20001`) |

### Advanced Test Suite (`sql/15_advanced_tests.sql`) — 14 Assertions
| Case | Scenario | Expected Behaviour |
| :---: | :--- | :--- |
| 1 | Freeze account (`1003`) + duplicate freeze | Status becomes `FROZEN`; repeat freeze raises `-20008` |
| 2 | Transfer FROM frozen account (`1003` → `1002`) | Raises `bank_pkg.e_inactive_account` (`-20006`) |
| 3 | Transfer TO frozen account (`1001` → `1003`) | Raises `bank_pkg.e_inactive_account` (`-20006`) |
| 4 | Unfreeze account (`1003`) + unknown account (`9999`) | `1003` restored to `ACTIVE`; `9999` raises `-20001` |
| 5 | Transfer within daily limit (`1003` → `1002`, `2000.00`) | Succeeds; today's cumulative total becomes `2000.00` |
| 6 | Transfer exceeding daily limit (`1003` → `1002`, `14000.00`) | Raises `e_daily_limit_exceeded` (`-20010`); balance unchanged |
| 7 | Transaction history for valid account (`1001`) | Prints debit/credit entries newest-first |
| 8 | Transaction history for unknown account (`9999`) | Raises `-20001` |
| 9a–9b | Monthly summary (`1001` active & `1004` zero-txn) | `1001` shows `>= 2` txns; `1004` shows `0` txns, `0` debit, `0` credit |
| 10 | Cursor report (`1001`, `1004`, `9999`) + cursor types demo | Valid & 0-txn handled; `9999` raises `-20001` |
| 11 | `BULK COLLECT` + `FORALL` batch interest | Updates `>= 2` `ACTIVE` `SAVINGS` rows (rolled back via savepoint) |
| 12 | Dynamic SQL search + injection guard | Valid search succeeds; `'BALANCE; DROP TABLE accounts--'` raises `-20012` |
| 13 | Analytical functions (`ROW_NUMBER`, `RANK`, `DENSE_RANK`, `SUM OVER`) | Returns ranked metrics across all accounts |

---

## 11. Sample SQL Queries & Expected Outputs

### Balance Enquiry
```sql
SELECT bank_pkg.get_balance(1001) AS balance FROM dual;
```
*Expected output (on freshly seeded `01` data):* `10000`

### Account Statement (`sql/05_trigger_view_index.sql`)
```sql
SELECT account_id, txn_id, entry_type, counterparty_account_id, signed_amount, remarks
  FROM v_account_statement
 WHERE account_id = 1001
 ORDER BY txn_date DESC, txn_id DESC;
```
*Expected output (on freshly seeded `01` data):*
| ACCOUNT_ID | TXN_ID | ENTRY_TYPE | COUNTERPARTY_ACCOUNT_ID | SIGNED_AMOUNT | REMARKS |
| :---: | :---: | :--- | :---: | :---: | :--- |
| 1001 | 2 | CREDIT | 1003 | 2500 | Invoice settlement |
| 1001 | 1 | DEBIT | 1002 | -1000 | Initial sample transfer |

### Balance Ranking (`sql/14_analytical_queries.sql`)
```sql
SELECT account_id, holder_name, account_type, balance,
       ROW_NUMBER() OVER (ORDER BY balance DESC, account_id) AS row_num,
       RANK()       OVER (ORDER BY balance DESC)             AS bal_rank,
       DENSE_RANK() OVER (ORDER BY balance DESC)             AS bal_dense_rank
  FROM accounts;
```
*Expected output (on freshly seeded `01` data):*
| ACCOUNT_ID | HOLDER_NAME | ACCOUNT_TYPE | BALANCE | ROW_NUM | BAL_RANK | BAL_DENSE_RANK |
| :---: | :--- | :--- | :---: | :---: | :---: | :---: |
| 1003 | Rohan Verma | CURRENT | 25000 | 1 | 1 | 1 |
| 1001 | Aarav Sharma | SAVINGS | 10000 | 2 | 2 | 2 |
| 1002 | Priya Nair | SAVINGS | 5000 | 3 | 3 | 3 |
| 1004 | Meera Iyer | SAVINGS | 1500 | 4 | 4 | 4 |

---

## 12. Limitations & Future Improvements

- **Untested on Live Oracle**: Scripts need execution in Oracle XE or FreeSQL to confirm live output.
- **`DBMS_SCHEDULER` Privileges**: The nightly scheduler example in `sql/14_analytical_queries.sql` is commented out because FreeSQL and restricted Oracle XE users often lack `CREATE JOB` (`ORA-27486`).
- **Opening/Closing Balance Baseline**: `v_monthly_transaction_summary` derives historical month balances backwards from live `accounts.balance` and `txns`; seeded `01_tables_and_data.sql` sample transactions were inserted independently of opening balances.
- **Future Enhancements**: Deposit/withdrawal procedures, transaction reversal workflows, per-account custom daily limits, and role-based database privileges.

---

## Interview Preparation Docs

See [docs/interview_questions.md](docs/interview_questions.md) for 17 technical interview questions and answers based directly on this codebase.
