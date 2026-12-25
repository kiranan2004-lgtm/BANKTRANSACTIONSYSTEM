-- ============================================================================
-- Step 11 (Feature 5): Cursor-Based Transaction Report
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Demonstrates procedural row-by-row processing of an account's
--    transactions using explicit cursors, implicit cursors, and cursor FOR loops.
-- 2. Why needed in banking:
--    Batch report generators, EOD statement formatting, and complex row-by-row
--    business rules often require cursor processing.
-- 3. Oracle SQL/PLSQL concepts used:
--    - Explicit cursor with OPEN, FETCH, CLOSE, %ROWTYPE, %NOTFOUND, %ROWCOUNT, %ISOPEN
--    - Implicit cursor attributes (SQL%ROWCOUNT, SQL%FOUND)
--    - Cursor FOR loop (automatic open/fetch/close)
--    - Exception handling ensuring cursors are closed on failure
-- 4. How it executes:
--    - generate_cursor_txn_report: validates account via implicit SELECT INTO
--      (printing SQL%ROWCOUNT), opens explicit cursor c_txns, fetches row by row,
--      handles 0-row accounts cleanly, and closes the cursor safely.
--    - demo_cursor_types: contrasts an implicit DML cursor (inside a safe
--      SAVEPOINT + ROLLBACK), an explicit cursor, and a cursor FOR loop.
-- 5. Expected output:
--    Procedures GENERATE_CURSOR_TXN_REPORT and DEMO_CURSOR_TYPES created.
-- 6. Interview questions:
--    Q1: What is the difference between an implicit and an explicit cursor?
--        Oracle creates an implicit cursor automatically for single-row SELECT
--        INTO and DML statements (checked via SQL%ROWCOUNT / SQL%FOUND). An
--        explicit cursor is declared by the developer for multi-row queries and
--        controlled with OPEN, FETCH, and CLOSE (or a cursor FOR loop).
--    Q2: Why is a cursor FOR loop often preferred over manual OPEN/FETCH/CLOSE?
--        It automatically declares the record, opens, fetches, exits on
--        %NOTFOUND, and closes the cursor even if an exception occurs.
-- ============================================================================

-- 1. Main Explicit Cursor Report Procedure (OPEN / FETCH / CLOSE)
CREATE OR REPLACE PROCEDURE generate_cursor_txn_report (
    p_account_id IN accounts.account_id%TYPE
)
IS
    v_holder_name accounts.holder_name%TYPE;
    v_balance     accounts.balance%TYPE;

    -- Explicit parameterized cursor
    CURSOR c_txns (cp_acc_id accounts.account_id%TYPE) IS
        SELECT s.txn_id,
               s.entry_type,
               s.amount,
               s.txn_type,
               s.txn_date
          FROM v_account_statement s
         WHERE s.account_id = cp_acc_id
         ORDER BY s.txn_date DESC, s.txn_id DESC;

    v_txn_rec c_txns%ROWTYPE;
BEGIN
    IF p_account_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ID cannot be NULL.');
    END IF;

    -- Implicit cursor: single-row SELECT INTO
    SELECT holder_name, balance
      INTO v_holder_name, v_balance
      FROM accounts
     WHERE account_id = p_account_id;

    DBMS_OUTPUT.PUT_LINE('=== Explicit Cursor Report for ' || v_holder_name ||
                         ' (Account ' || p_account_id || ', Balance: ' || v_balance || ') ===');
    DBMS_OUTPUT.PUT_LINE('Implicit cursor SQL%ROWCOUNT = ' || SQL%ROWCOUNT);

    -- Explicit cursor lifecycle: OPEN -> FETCH -> CLOSE
    OPEN c_txns(p_account_id);
    LOOP
        FETCH c_txns INTO v_txn_rec;
        EXIT WHEN c_txns%NOTFOUND;

        DBMS_OUTPUT.PUT_LINE(
            '#' || v_txn_rec.txn_id ||
            ' | ' || RPAD(v_txn_rec.entry_type, 6) ||
            ' | Amount: ' || TO_CHAR(v_txn_rec.amount, '9999990.00') ||
            ' | Type: ' || v_txn_rec.txn_type ||
            ' | Date: ' || TO_CHAR(v_txn_rec.txn_date, 'YYYY-MM-DD HH24:MI:SS')
        );
    END LOOP;

    IF c_txns%ROWCOUNT = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No transactions found for Account ' || p_account_id || '.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Total records fetched: ' || c_txns%ROWCOUNT);
    END IF;

    CLOSE c_txns;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
    WHEN OTHERS THEN
        IF c_txns%ISOPEN THEN
            CLOSE c_txns;
        END IF;
        RAISE;
END generate_cursor_txn_report;
/

-- 2. Demonstration of All Three Cursor Styles: Implicit, Explicit, and Cursor FOR Loop
CREATE OR REPLACE PROCEDURE demo_cursor_types (
    p_account_id IN accounts.account_id%TYPE
)
IS
    v_exists NUMBER := 0;

    CURSOR c_for_txns IS
        SELECT txn_id, entry_type, amount, txn_type, txn_date
          FROM v_account_statement
         WHERE account_id = p_account_id
         ORDER BY txn_date DESC, txn_id DESC;
BEGIN
    SELECT COUNT(*)
      INTO v_exists
      FROM accounts
     WHERE account_id = p_account_id;

    IF v_exists = 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
    END IF;

    -- Style A: Implicit Cursor with DML + SQL%ROWCOUNT (non-destructive via SAVEPOINT)
    SAVEPOINT sp_implicit_demo;
    UPDATE txns
       SET remarks = NVL(remarks, 'Transfer')
     WHERE from_account_id = p_account_id;

    DBMS_OUTPUT.PUT_LINE('[Implicit Cursor] Outgoing txns touched (SQL%ROWCOUNT): ' || SQL%ROWCOUNT);
    ROLLBACK TO sp_implicit_demo;

    -- Style B: Explicit Cursor (calls the OPEN/FETCH/CLOSE procedure above)
    generate_cursor_txn_report(p_account_id);

    -- Style C: Cursor FOR Loop (Oracle opens, fetches, and closes automatically)
    DBMS_OUTPUT.PUT_LINE('--- [Cursor FOR Loop] Summary for Account ' || p_account_id || ' ---');
    FOR r_item IN c_for_txns LOOP
        DBMS_OUTPUT.PUT_LINE(
            '[FOR LOOP] TXN #' || r_item.txn_id ||
            ' | ' || r_item.entry_type ||
            ' | ' || r_item.amount ||
            ' | ' || TO_CHAR(r_item.txn_date, 'YYYY-MM-DD')
        );
    END LOOP;
END demo_cursor_types;
/
