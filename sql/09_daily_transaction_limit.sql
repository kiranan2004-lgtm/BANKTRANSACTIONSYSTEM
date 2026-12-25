-- ============================================================================
-- Step 9 (Feature 2): Configurable Daily Transaction Limit (Concurrency-Safe)
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Limits how much money an account can transfer in a single calendar day
--    and prevents two simultaneous transfers from bypassing that limit.
-- 2. Why needed in banking:
--    Reduces fraud exposure and satisfies RBI/regulatory daily transfer caps.
-- 3. Oracle SQL/PLSQL concepts used:
--    - Configuration table (bank_config) for runtime limit changes
--    - SUM(), COUNT(), GROUP BY, NVL()
--    - Package (bank_limit_pkg) + PRAGMA EXCEPTION_INIT (-20010, -20011)
--    - Concurrency-safe row locking (FOR UPDATE BEFORE checking daily SUM)
--    - SAVEPOINT and ROLLBACK TO savepoint without hidden COMMITs
-- 4. How it executes:
--    Locks sender & receiver rows in ascending ID order first. Because any
--    concurrent transfer from the same sender must wait for that row lock,
--    when the next session resumes and sums today's TXNS, the prior commit
--    is guaranteed to be visible.
-- 5. Expected output:
--    Table BANK_CONFIG created (limit = 15000.00), package BANK_LIMIT_PKG
--    compiled, and a daily transfer summary query printed.
-- 6. Interview questions:
--    Q1: Why must we lock the sender's ACCOUNTS row BEFORE querying SUM(amount)
--        from TXNS?
--        Without locking first, two concurrent sessions could both read today's
--        sum as 0, pass the limit check, and together exceed the daily limit.
--    Q2: Why store the daily limit in BANK_CONFIG instead of hardcoding it?
--        So operations teams can adjust limits without recompiling PL/SQL code.
-- ============================================================================

-- 1. Configuration table for banking limits
CREATE TABLE bank_config (
    config_key   VARCHAR2(50),
    config_value NUMBER(12, 2)                    NOT NULL,
    description  VARCHAR2(200),
    updated_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_bank_config     PRIMARY KEY (config_key),
    CONSTRAINT chk_bank_cfg_val   CHECK (config_value > 0)
);

INSERT INTO bank_config (config_key, config_value, description)
VALUES ('DAILY_TRANSFER_LIMIT', 15000.00, 'Maximum outgoing transfer amount per account per day');

COMMIT;

-- 2. Package enforcing configurable daily limits cleanly alongside bank_pkg
CREATE OR REPLACE PACKAGE bank_limit_pkg AS
    e_daily_limit_exceeded EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_daily_limit_exceeded, -20010);

    e_invalid_limit EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_invalid_limit, -20011);

    FUNCTION get_daily_limit RETURN NUMBER;

    PROCEDURE set_daily_limit (
        p_new_limit IN bank_config.config_value%TYPE
    );

    FUNCTION get_today_transfer_total (
        p_account_id IN accounts.account_id%TYPE
    ) RETURN NUMBER;

    -- Concurrency-safe transfer with daily limit check (caller manages COMMIT)
    PROCEDURE transfer_with_limit (
        p_from_account IN accounts.account_id%TYPE,
        p_to_account   IN accounts.account_id%TYPE,
        p_amount       IN txns.amount%TYPE,
        p_remarks      IN txns.remarks%TYPE DEFAULT 'Fund Transfer'
    );
END bank_limit_pkg;
/

CREATE OR REPLACE PACKAGE BODY bank_limit_pkg AS

    PROCEDURE lock_account_row (
        p_account_id IN  accounts.account_id%TYPE,
        p_role       IN  VARCHAR2,
        p_balance    OUT accounts.balance%TYPE,
        p_status     OUT accounts.status%TYPE
    ) IS
    BEGIN
        SELECT balance, status
          INTO p_balance, p_status
          FROM accounts
         WHERE account_id = p_account_id
           FOR UPDATE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            IF p_role = 'SENDER' THEN
                RAISE_APPLICATION_ERROR(-20004, 'Sender account ' || p_account_id || ' does not exist.');
            ELSE
                RAISE_APPLICATION_ERROR(-20005, 'Receiver account ' || p_account_id || ' does not exist.');
            END IF;
    END lock_account_row;

    FUNCTION get_daily_limit RETURN NUMBER IS
        v_limit bank_config.config_value%TYPE;
    BEGIN
        SELECT config_value
          INTO v_limit
          FROM bank_config
         WHERE config_key = 'DAILY_TRANSFER_LIMIT';

        RETURN v_limit;
    END get_daily_limit;

    PROCEDURE set_daily_limit (
        p_new_limit IN bank_config.config_value%TYPE
    ) IS
    BEGIN
        IF p_new_limit IS NULL OR p_new_limit <= 0 THEN
            RAISE_APPLICATION_ERROR(-20011, 'Daily transfer limit must be greater than zero.');
        END IF;

        UPDATE bank_config
           SET config_value = p_new_limit,
               updated_at   = SYSTIMESTAMP
         WHERE config_key   = 'DAILY_TRANSFER_LIMIT';
    END set_daily_limit;

    FUNCTION get_today_transfer_total (
        p_account_id IN accounts.account_id%TYPE
    ) RETURN NUMBER IS
        v_today_total NUMBER(12, 2);
    BEGIN
        SELECT NVL(SUM(amount), 0)
          INTO v_today_total
          FROM txns
         WHERE from_account_id = p_account_id
           AND status   = 'SUCCESS'
           AND txn_type = 'TRANSFER'
           AND txn_date >= CAST(TRUNC(SYSDATE) AS TIMESTAMP)
           AND txn_date <  CAST(TRUNC(SYSDATE) + 1 AS TIMESTAMP);

        RETURN v_today_total;
    END get_today_transfer_total;

    PROCEDURE transfer_with_limit (
        p_from_account IN accounts.account_id%TYPE,
        p_to_account   IN accounts.account_id%TYPE,
        p_amount       IN txns.amount%TYPE,
        p_remarks      IN txns.remarks%TYPE DEFAULT 'Fund Transfer'
    )
    IS
        v_first_id      accounts.account_id%TYPE;
        v_second_id     accounts.account_id%TYPE;
        v_first_role    VARCHAR2(10);
        v_second_role   VARCHAR2(10);
        v_first_bal     accounts.balance%TYPE;
        v_first_status  accounts.status%TYPE;
        v_second_bal    accounts.balance%TYPE;
        v_second_status accounts.status%TYPE;
        v_from_balance  accounts.balance%TYPE;
        v_from_status   accounts.status%TYPE;
        v_to_status     accounts.status%TYPE;
        v_daily_limit   bank_config.config_value%TYPE;
        v_today_total   NUMBER(12, 2);
        v_today_count   NUMBER;
    BEGIN
        SAVEPOINT sp_before_limit_transfer;

        -- 1. Basic input validation
        IF p_amount IS NULL OR p_amount <= 0 THEN
            RAISE_APPLICATION_ERROR(-20002, 'Transfer amount must be greater than zero.');
        END IF;

        IF p_from_account IS NULL OR p_to_account IS NULL THEN
            RAISE_APPLICATION_ERROR(-20003, 'Both sender and receiver account IDs are required.');
        END IF;

        IF p_from_account = p_to_account THEN
            RAISE_APPLICATION_ERROR(-20003, 'Sender and receiver accounts cannot be the same.');
        END IF;

        -- 2. Acquire deterministic row locks FIRST (deadlock-safe + serializes
        --    concurrent transfers from the same sender before daily SUM check)
        v_first_id  := LEAST(p_from_account, p_to_account);
        v_second_id := GREATEST(p_from_account, p_to_account);

        IF v_first_id = p_from_account THEN
            v_first_role  := 'SENDER';
            v_second_role := 'RECEIVER';
        ELSE
            v_first_role  := 'RECEIVER';
            v_second_role := 'SENDER';
        END IF;

        lock_account_row(v_first_id,  v_first_role,  v_first_bal,  v_first_status);
        lock_account_row(v_second_id, v_second_role, v_second_bal, v_second_status);

        IF p_from_account = v_first_id THEN
            v_from_balance := v_first_bal;
            v_from_status  := v_first_status;
            v_to_status    := v_second_status;
        ELSE
            v_from_balance := v_second_bal;
            v_from_status  := v_second_status;
            v_to_status    := v_first_status;
        END IF;

        -- 3. Validate account status
        IF v_from_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20006, 'Sender account ' || p_from_account || ' is ' || v_from_status || ' (must be ACTIVE).');
        END IF;

        IF v_to_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20006, 'Receiver account ' || p_to_account || ' is ' || v_to_status || ' (must be ACTIVE).');
        END IF;

        -- 4. Check daily transfer limit AFTER row lock is held
        v_daily_limit := get_daily_limit();

        SELECT NVL(SUM(amount), 0), COUNT(*)
          INTO v_today_total, v_today_count
          FROM txns
         WHERE from_account_id = p_from_account
           AND status   = 'SUCCESS'
           AND txn_type = 'TRANSFER'
           AND txn_date >= CAST(TRUNC(SYSDATE) AS TIMESTAMP)
           AND txn_date <  CAST(TRUNC(SYSDATE) + 1 AS TIMESTAMP);

        IF v_today_total + p_amount > v_daily_limit THEN
            RAISE_APPLICATION_ERROR(
                -20010,
                'Daily transfer limit exceeded for account ' || p_from_account ||
                '. Limit: ' || v_daily_limit ||
                ', Used today (' || v_today_count || ' txns): ' || v_today_total ||
                ', Requested: ' || p_amount
            );
        END IF;

        -- 5. Check sufficient funds
        IF v_from_balance < p_amount THEN
            RAISE_APPLICATION_ERROR(
                -20007,
                'Insufficient balance in account ' || p_from_account ||
                '. Available: ' || v_from_balance || ', Requested: ' || p_amount
            );
        END IF;

        -- 6. Perform debit, credit, and transaction logging (caller commits)
        UPDATE accounts
           SET balance = balance - p_amount
         WHERE account_id = p_from_account;

        UPDATE accounts
           SET balance = balance + p_amount
         WHERE account_id = p_to_account;

        INSERT INTO txns (
            txn_id, from_account_id, to_account_id, amount, txn_type, status, remarks, txn_date
        ) VALUES (
            txns_seq.NEXTVAL, p_from_account, p_to_account, p_amount, 'TRANSFER', 'SUCCESS', p_remarks, SYSTIMESTAMP
        );

    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_before_limit_transfer;
            RAISE;
    END transfer_with_limit;

END bank_limit_pkg;
/

-- Daily outgoing transfer summary per account using SUM(), COUNT(), GROUP BY
SELECT t.from_account_id                                      AS account_id,
       COUNT(*)                                               AS txns_today,
       NVL(SUM(t.amount), 0)                                  AS total_transferred_today,
       cfg.config_value - NVL(SUM(t.amount), 0)               AS remaining_daily_limit
  FROM txns t
 CROSS JOIN bank_config cfg
 WHERE cfg.config_key = 'DAILY_TRANSFER_LIMIT'
   AND t.status       = 'SUCCESS'
   AND t.txn_type     = 'TRANSFER'
   AND t.txn_date    >= CAST(TRUNC(SYSDATE) AS TIMESTAMP)
   AND t.txn_date    <  CAST(TRUNC(SYSDATE) + 1 AS TIMESTAMP)
 GROUP BY t.from_account_id, cfg.config_value
 ORDER BY total_transferred_today DESC;
