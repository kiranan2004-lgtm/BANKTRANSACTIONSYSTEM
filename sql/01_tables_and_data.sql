-- ============================================================================
-- Step 1: Core Tables, Constraints, Sequences, and Sample Data
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================

-- 1. ACCOUNTS table: stores customer bank accounts and current balances
CREATE TABLE accounts (
    account_id   NUMBER(10),
    holder_name  VARCHAR2(100)                     NOT NULL,
    account_type VARCHAR2(20)  DEFAULT 'SAVINGS'   NOT NULL,
    balance      NUMBER(12, 2) DEFAULT 0           NOT NULL,
    status       VARCHAR2(10)  DEFAULT 'ACTIVE'    NOT NULL,
    created_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_accounts     PRIMARY KEY (account_id),
    CONSTRAINT chk_acc_type    CHECK (account_type IN ('SAVINGS', 'CURRENT')),
    CONSTRAINT chk_acc_balance CHECK (balance >= 0),
    CONSTRAINT chk_acc_status  CHECK (status IN ('ACTIVE', 'FROZEN', 'CLOSED'))
);

-- 2. TXNS table: stores money transfer records between accounts
CREATE TABLE txns (
    txn_id          NUMBER(12),
    from_account_id NUMBER(10)                       NOT NULL,
    to_account_id   NUMBER(10)                       NOT NULL,
    amount          NUMBER(12, 2)                    NOT NULL,
    txn_type        VARCHAR2(20)  DEFAULT 'TRANSFER' NOT NULL,
    status          VARCHAR2(20)  DEFAULT 'SUCCESS'  NOT NULL,
    remarks         VARCHAR2(200),
    txn_date        TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_txns           PRIMARY KEY (txn_id),
    CONSTRAINT fk_txns_from_acc  FOREIGN KEY (from_account_id) REFERENCES accounts (account_id),
    CONSTRAINT fk_txns_to_acc    FOREIGN KEY (to_account_id)   REFERENCES accounts (account_id),
    CONSTRAINT chk_txns_amount   CHECK (amount > 0),
    CONSTRAINT chk_txns_type     CHECK (txn_type IN ('TRANSFER', 'REVERSAL')),
    CONSTRAINT chk_txns_status   CHECK (status IN ('SUCCESS', 'FAILED')),
    CONSTRAINT chk_txns_diff_acc CHECK (from_account_id <> to_account_id)
);

-- 3. AUDIT_LOG table: records balance changes for compliance and tracking
CREATE TABLE audit_log (
    audit_id    NUMBER(12),
    account_id  NUMBER(10)                        NOT NULL,
    action_type VARCHAR2(20)                      NOT NULL,
    old_balance NUMBER(12, 2),
    new_balance NUMBER(12, 2),
    changed_by  VARCHAR2(128) DEFAULT USER        NOT NULL,
    changed_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_audit_log     PRIMARY KEY (audit_id),
    CONSTRAINT fk_audit_acc     FOREIGN KEY (account_id) REFERENCES accounts (account_id),
    CONSTRAINT chk_audit_action CHECK (action_type IN ('INSERT', 'UPDATE', 'DELETE'))
);

-- 4. Sequences for auto-generating unique IDs
CREATE SEQUENCE txns_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

CREATE SEQUENCE audit_log_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

-- 5. Sample Data: Accounts
INSERT INTO accounts (account_id, holder_name, account_type, balance, status)
VALUES (1001, 'Aarav Sharma', 'SAVINGS', 10000.00, 'ACTIVE');

INSERT INTO accounts (account_id, holder_name, account_type, balance, status)
VALUES (1002, 'Priya Nair', 'SAVINGS', 5000.00, 'ACTIVE');

INSERT INTO accounts (account_id, holder_name, account_type, balance, status)
VALUES (1003, 'Rohan Verma', 'CURRENT', 25000.00, 'ACTIVE');

INSERT INTO accounts (account_id, holder_name, account_type, balance, status)
VALUES (1004, 'Meera Iyer', 'SAVINGS', 1500.00, 'FROZEN');

-- 6. Sample Data: Initial Transactions
INSERT INTO txns (txn_id, from_account_id, to_account_id, amount, txn_type, status, remarks)
VALUES (txns_seq.NEXTVAL, 1001, 1002, 1000.00, 'TRANSFER', 'SUCCESS', 'Initial sample transfer');

INSERT INTO txns (txn_id, from_account_id, to_account_id, amount, txn_type, status, remarks)
VALUES (txns_seq.NEXTVAL, 1003, 1001, 2500.00, 'TRANSFER', 'SUCCESS', 'Invoice settlement');

-- 7. Sample Data: Initial Audit Log entries
INSERT INTO audit_log (audit_id, account_id, action_type, old_balance, new_balance)
VALUES (audit_log_seq.NEXTVAL, 1001, 'INSERT', NULL, 10000.00);

INSERT INTO audit_log (audit_id, account_id, action_type, old_balance, new_balance)
VALUES (audit_log_seq.NEXTVAL, 1002, 'INSERT', NULL, 5000.00);

COMMIT;

-- 8. Quick verification queries
SELECT account_id, holder_name, account_type, balance, status FROM accounts ORDER BY account_id;
SELECT txn_id, from_account_id, to_account_id, amount, txn_type, status, remarks FROM txns ORDER BY txn_id;
SELECT audit_id, account_id, action_type, old_balance, new_balance, changed_by FROM audit_log ORDER BY audit_id;
