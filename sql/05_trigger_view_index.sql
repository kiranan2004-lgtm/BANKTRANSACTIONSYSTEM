-- ============================================================================
-- Step 5: Audit Trigger, Statement View, and Transaction Indexes
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================

-- 1. Row-level Trigger: automatically logs every balance change to AUDIT_LOG
CREATE OR REPLACE TRIGGER trg_accounts_balance_audit
    AFTER INSERT OR UPDATE OF balance ON accounts
    FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO audit_log (
            audit_id, account_id, action_type, old_balance, new_balance, changed_by, changed_at
        ) VALUES (
            audit_log_seq.NEXTVAL, :NEW.account_id, 'INSERT', NULL, :NEW.balance, USER, SYSTIMESTAMP
        );
    ELSIF UPDATING('balance') THEN
        -- Record an audit entry only when the balance value actually changes
        IF NVL(:OLD.balance, -1) <> NVL(:NEW.balance, -1) THEN
            INSERT INTO audit_log (
                audit_id, account_id, action_type, old_balance, new_balance, changed_by, changed_at
            ) VALUES (
                audit_log_seq.NEXTVAL, :NEW.account_id, 'UPDATE', :OLD.balance, :NEW.balance, USER, SYSTIMESTAMP
            );
        END IF;
    END IF;
END trg_accounts_balance_audit;
/

-- 2. Statement View: shows both DEBIT and CREDIT entries per account
CREATE OR REPLACE VIEW v_account_statement AS
SELECT t.from_account_id AS account_id,
       a.holder_name,
       t.txn_id,
       t.txn_date,
       'DEBIT'           AS entry_type,
       t.to_account_id   AS counterparty_account_id,
       t.amount,
       -t.amount         AS signed_amount,
       t.txn_type,
       t.status,
       t.remarks
  FROM txns t
  JOIN accounts a
    ON a.account_id = t.from_account_id
UNION ALL
SELECT t.to_account_id   AS account_id,
       a.holder_name,
       t.txn_id,
       t.txn_date,
       'CREDIT'          AS entry_type,
       t.from_account_id AS counterparty_account_id,
       t.amount,
       t.amount          AS signed_amount,
       t.txn_type,
       t.status,
       t.remarks
  FROM txns t
  JOIN accounts a
    ON a.account_id = t.to_account_id;

-- 3. Indexes on TXNS (Oracle does NOT automatically index Foreign Key columns)
--    Speeds up statement queries filtering by sender/receiver and ordering by date
CREATE INDEX idx_txns_from_date ON txns (from_account_id, txn_date);
CREATE INDEX idx_txns_to_date   ON txns (to_account_id, txn_date);

-- Quick check: view Aarav's statement (Account 1001)
SELECT account_id, txn_id, entry_type, counterparty_account_id, signed_amount, remarks
  FROM v_account_statement
 WHERE account_id = 1001
 ORDER BY txn_date, txn_id;
