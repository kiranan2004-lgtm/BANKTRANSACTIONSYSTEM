# Database Design & Architecture

This document explains the relational schema, constraints, sequences, indexes, views, triggers, and concurrency design of the **Bank Transaction Management System**.

---

## 1. Entity-Relationship (ER) Diagram

```mermaid
erDiagram
    ACCOUNTS ||--o{ TXNS : "sends (from_account_id)"
    ACCOUNTS ||--o{ TXNS : "receives (to_account_id)"
    ACCOUNTS ||--o{ AUDIT_LOG : "audited in (account_id)"

    ACCOUNTS {
        NUMBER(10) account_id PK
        VARCHAR2(100) holder_name
        VARCHAR2(20) account_type "SAVINGS | CURRENT"
        NUMBER(12_2) balance "CHECK >= 0"
        VARCHAR2(10) status "ACTIVE | FROZEN | CLOSED"
        TIMESTAMP created_at
    }

    TXNS {
        NUMBER(12) txn_id PK
        NUMBER(10) from_account_id FK
        NUMBER(10) to_account_id FK
        NUMBER(12_2) amount "CHECK > 0"
        VARCHAR2(20) txn_type "TRANSFER | REVERSAL"
        VARCHAR2(20) status "SUCCESS | FAILED"
        VARCHAR2(200) remarks
        TIMESTAMP txn_date
    }

    AUDIT_LOG {
        NUMBER(12) audit_id PK
        NUMBER(10) account_id FK
        VARCHAR2(20) action_type "INSERT | UPDATE | DELETE"
        NUMBER(12_2) old_balance
        NUMBER(12_2) new_balance
        VARCHAR2(128) changed_by
        TIMESTAMP changed_at
    }

    BANK_CONFIG {
        VARCHAR2(50) config_key PK
        NUMBER(12_2) config_value "CHECK > 0"
        VARCHAR2(200) description
        TIMESTAMP updated_at
    }
```

---

## 2. Table Specifications & Constraints

### `ACCOUNTS`
| Column | Data Type | Constraints | Purpose |
| :--- | :--- | :--- | :--- |
| `account_id` | `NUMBER(10)` | `PRIMARY KEY (pk_accounts)` | Unique account identifier |
| `holder_name` | `VARCHAR2(100)` | `NOT NULL` | Customer full name |
| `account_type` | `VARCHAR2(20)` | `DEFAULT 'SAVINGS' NOT NULL`, `CHECK (SAVINGS, CURRENT)` | Account category |
| `balance` | `NUMBER(12, 2)` | `DEFAULT 0 NOT NULL`, `CHECK (balance >= 0)` | Current available balance |
| `status` | `VARCHAR2(10)` | `DEFAULT 'ACTIVE' NOT NULL`, `CHECK (ACTIVE, FROZEN, CLOSED)` | Operational account state |
| `created_at` | `TIMESTAMP` | `DEFAULT SYSTIMESTAMP NOT NULL` | Account creation timestamp |

### `TXNS`
| Column | Data Type | Constraints | Purpose |
| :--- | :--- | :--- | :--- |
| `txn_id` | `NUMBER(12)` | `PRIMARY KEY (pk_txns)` | Generated via `txns_seq` |
| `from_account_id` | `NUMBER(10)` | `NOT NULL`, `FOREIGN KEY -> accounts(account_id)` | Sender account |
| `to_account_id` | `NUMBER(10)` | `NOT NULL`, `FOREIGN KEY -> accounts(account_id)` | Receiver account |
| `amount` | `NUMBER(12, 2)` | `NOT NULL`, `CHECK (amount > 0)` | Transfer amount |
| `txn_type` | `VARCHAR2(20)` | `DEFAULT 'TRANSFER' NOT NULL`, `CHECK (TRANSFER, REVERSAL)` | Transaction kind |
| `status` | `VARCHAR2(20)` | `DEFAULT 'SUCCESS' NOT NULL`, `CHECK (SUCCESS, FAILED)` | Execution status |
| `remarks` | `VARCHAR2(200)` | Nullable | Transfer note |
| `txn_date` | `TIMESTAMP` | `DEFAULT SYSTIMESTAMP NOT NULL` | Transaction timestamp |

Table-level rule: `chk_txns_diff_acc CHECK (from_account_id <> to_account_id)` prevents self-transfers at the storage layer.

### `AUDIT_LOG`
| Column | Data Type | Constraints | Purpose |
| :--- | :--- | :--- | :--- |
| `audit_id` | `NUMBER(12)` | `PRIMARY KEY (pk_audit_log)` | Generated via `audit_log_seq` |
| `account_id` | `NUMBER(10)` | `NOT NULL`, `FOREIGN KEY -> accounts(account_id)` | Account whose balance changed |
| `action_type` | `VARCHAR2(20)` | `NOT NULL`, `CHECK (INSERT, UPDATE, DELETE)` | DML operation type |
| `old_balance` | `NUMBER(12, 2)` | Nullable (`NULL` on `INSERT`) | Balance before update |
| `new_balance` | `NUMBER(12, 2)` | Nullable | Balance after update |
| `changed_by` | `VARCHAR2(128)` | `DEFAULT USER NOT NULL` | Database user |
| `changed_at` | `TIMESTAMP` | `DEFAULT SYSTIMESTAMP NOT NULL` | Audit timestamp |

### `BANK_CONFIG`
| Column | Data Type | Constraints | Purpose |
| :--- | :--- | :--- | :--- |
| `config_key` | `VARCHAR2(50)` | `PRIMARY KEY (pk_bank_config)` | Setting name (`DAILY_TRANSFER_LIMIT`) |
| `config_value` | `NUMBER(12, 2)` | `NOT NULL`, `CHECK (config_value > 0)` | Configurable numeric threshold |
| `description` | `VARCHAR2(200)` | Nullable | Operational description |
| `updated_at` | `TIMESTAMP` | `DEFAULT SYSTIMESTAMP NOT NULL` | Last update timestamp |

---

## 3. Sequences, Indexes, Views & Triggers

| Object | Type | Purpose |
| :--- | :--- | :--- |
| `txns_seq` | `SEQUENCE` | Sequential primary keys for `txns` (`START WITH 1 INCREMENT BY 1 NOCACHE`) |
| `audit_log_seq` | `SEQUENCE` | Sequential primary keys for `audit_log` |
| `idx_txns_from_date` | `INDEX` | Composite index on `txns(from_account_id, txn_date)` (Oracle does not auto-index FKs) |
| `idx_txns_to_date` | `INDEX` | Composite index on `txns(to_account_id, txn_date)` for statement & history lookups |
| `v_account_statement` | `VIEW` | `UNION ALL` ledger presenting `DEBIT` and `CREDIT` entries per account |
| `v_monthly_transaction_summary` | `VIEW` | Month-wise debit/credit totals, counts, and derived opening/closing balances |
| `trg_accounts_balance_audit` | `TRIGGER` | `AFTER INSERT OR UPDATE OF balance ON accounts` row-level audit writer |

---

## 4. Concurrency & Deadlock Prevention Flow

1. **Deterministic Lock Ordering**: Both `bank_pkg.transfer` and `bank_limit_pkg.transfer_with_limit` lock `LEAST(from_id, to_id)` before `GREATEST(from_id, to_id)` using `SELECT ... FOR UPDATE`. Two concurrent opposite transfers (`1001 -> 1002` and `1002 -> 1001`) always request locks in the same order (`1001` then `1002`), eliminating deadlocks (`ORA-00060`).
2. **Serialized Daily Limit Check**: `bank_limit_pkg.transfer_with_limit` acquires the sender's `FOR UPDATE` row lock **before** summing today's `txns`, so a second concurrent transfer from the same account waits until the first transaction commits or rolls back and then reads the updated committed sum.
3. **Savepoint Rollback**: Any validation or DML failure executes `ROLLBACK TO <savepoint>` and re-raises the error, guaranteeing zero partial debits/credits.
