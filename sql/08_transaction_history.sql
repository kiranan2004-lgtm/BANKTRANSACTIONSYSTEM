-- ============================================================================
-- Step 8 (Feature 1): Transaction History with Date Filters
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Retrieves an account's debit and credit history within a date range,
--    sorted newest-first, while validating the account ID and date range.
-- 2. Why needed in banking:
--    Powers customer mini-statements, passbook filters, and dispute checks.
-- 3. Oracle SQL/PLSQL concepts used:
--    - WHERE, BETWEEN, ORDER BY (DESC), JOIN, UNION ALL (via v_account_statement)
--    - DATE/TIMESTAMP functions: TRUNC(), SYSDATE, CAST(... AS TIMESTAMP)
--    - Stored procedure with default parameter values
--    - Exception handling for unknown accounts (-20001) & invalid dates (-20009)
-- 4. How it executes:
--    First validates account existence and date order, then opens a cursor FOR
--    loop over v_account_statement joined to counterparty account details and
--    prints newest transactions first.
-- 5. Expected output:
--    Procedure GET_TRANSACTION_HISTORY created, followed by a sample SQL query
--    listing Account 1001 transactions for the last 30 days.
-- 6. Interview questions:
--    Q1: Why avoid TRUNC(txn_date) on the table column inside WHERE?
--        Wrapping an indexed column in TRUNC() prevents Oracle from using a
--        standard B-tree index on txn_date. Using a range from TRUNC(start) to
--        TRUNC(end) + 0.99999 keeps index usage intact.
--    Q2: What happens if you omit ORDER BY in a query?
--        Oracle does not guarantee row order without an explicit ORDER BY.
-- ============================================================================

CREATE OR REPLACE PROCEDURE get_transaction_history (
    p_account_id IN accounts.account_id%TYPE,
    p_start_date IN DATE DEFAULT TRUNC(SYSDATE) - 30,
    p_end_date   IN DATE DEFAULT TRUNC(SYSDATE)
)
IS
    v_holder_name accounts.holder_name%TYPE;
    v_start_ts    TIMESTAMP;
    v_end_ts      TIMESTAMP;
    v_row_count   PLS_INTEGER := 0;
BEGIN
    -- 1. Validate account exists
    IF p_account_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ID cannot be NULL.');
    END IF;

    SELECT holder_name
      INTO v_holder_name
      FROM accounts
     WHERE account_id = p_account_id;

    -- 2. Validate date range
    IF p_start_date IS NULL OR p_end_date IS NULL THEN
        RAISE_APPLICATION_ERROR(-20009, 'Both start date and end date are required.');
    END IF;

    IF TRUNC(p_start_date) > TRUNC(p_end_date) THEN
        RAISE_APPLICATION_ERROR(-20009, 'Start date cannot be later than end date.');
    END IF;

    -- Cover full calendar days: [00:00:00 of start_date, 23:59:59 of end_date]
    v_start_ts := CAST(TRUNC(p_start_date) AS TIMESTAMP);
    v_end_ts   := CAST(TRUNC(p_end_date) + (86399 / 86400) AS TIMESTAMP);

    DBMS_OUTPUT.PUT_LINE('--- Transaction History for ' || v_holder_name ||
                         ' (Account ' || p_account_id || ') | ' ||
                         TO_CHAR(p_start_date, 'YYYY-MM-DD') || ' to ' ||
                         TO_CHAR(p_end_date, 'YYYY-MM-DD') || ' ---');

    -- 3. Retrieve debit and credit transactions sorted newest-first
    FOR r_txn IN (
        SELECT s.txn_id,
               s.txn_date,
               s.entry_type,
               s.counterparty_account_id,
               c.holder_name AS counterparty_name,
               s.amount,
               s.txn_type,
               s.status,
               s.remarks
          FROM v_account_statement s
          JOIN accounts c
            ON c.account_id = s.counterparty_account_id
         WHERE s.account_id = p_account_id
           AND s.txn_date BETWEEN v_start_ts AND v_end_ts
         ORDER BY s.txn_date DESC, s.txn_id DESC
    ) LOOP
        v_row_count := v_row_count + 1;
        DBMS_OUTPUT.PUT_LINE(
            'TXN #' || r_txn.txn_id ||
            ' | ' || TO_CHAR(r_txn.txn_date, 'YYYY-MM-DD HH24:MI:SS') ||
            ' | ' || RPAD(r_txn.entry_type, 6) ||
            ' | Amount: ' || TO_CHAR(r_txn.amount, '9999990.00') ||
            ' | Type: ' || r_txn.txn_type ||
            ' | Counterparty: ' || r_txn.counterparty_account_id || ' (' || r_txn.counterparty_name || ')' ||
            ' | Remarks: ' || NVL(r_txn.remarks, '-')
        );
    END LOOP;

    IF v_row_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No transactions found for Account ' || p_account_id || ' in this date range.');
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
END get_transaction_history;
/

-- Pure SQL equivalent using JOIN, WHERE, BETWEEN, and ORDER BY (last 30 days for Account 1001)
SELECT s.txn_id,
       s.txn_date,
       s.entry_type,
       s.counterparty_account_id,
       c.holder_name AS counterparty_name,
       s.amount,
       s.txn_type,
       s.remarks
  FROM v_account_statement s
  JOIN accounts c
    ON c.account_id = s.counterparty_account_id
 WHERE s.account_id = 1001
   AND s.txn_date BETWEEN CAST(TRUNC(SYSDATE) - 30 AS TIMESTAMP)
                      AND CAST(TRUNC(SYSDATE) + (86399 / 86400) AS TIMESTAMP)
 ORDER BY s.txn_date DESC, s.txn_id DESC;
