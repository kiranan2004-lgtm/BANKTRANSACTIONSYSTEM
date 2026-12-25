-- ============================================================================
-- Step 13 (Advanced): Safe Dynamic SQL using EXECUTE IMMEDIATE
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Allows flexible account searches with optional filters and dynamic
--    sorting (column + ASC/DESC) where static SQL alone cannot swap ORDER BY
--    columns dynamically.
-- 2. Why needed in banking:
--    Back-office admin portals and compliance search tools need dynamic
--    filtering and sorting without exposing the database to SQL injection.
-- 3. Oracle SQL/PLSQL concepts used:
--    - EXECUTE IMMEDIATE ... INTO (scalar)
--    - EXECUTE IMMEDIATE ... BULK COLLECT INTO ... USING (bind variables)
--    - SQL injection prevention:
--      * Bind variables (:b_status, :b_min_bal) for ALL user values
--      * Strict allowlist validation for dynamic column name & sort direction
-- 4. How it executes:
--    First validates p_sort_col and p_sort_dir against fixed allowlists
--    (rejecting malicious strings with ORA-20012), then builds the SQL string
--    and passes filter values strictly via bind variables in USING.
-- 5. Expected output:
--    Procedure SEARCH_ACCOUNTS_DYNAMIC created and sample filtered search
--    executed safely.
-- 6. Interview questions:
--    Q1: Why can't you pass a column name or ASC/DESC as a bind variable?
--        Bind variables only represent literal data values, never SQL keywords
--        or object/column identifiers. Identifiers must be allowlist-validated.
--    Q2: How do bind variables prevent SQL injection and improve performance?
--        Values are never parsed as SQL code (blocking injection), and Oracle
--        can reuse the same parsed execution plan in the Shared Pool.
-- ============================================================================

CREATE OR REPLACE PROCEDURE search_accounts_dynamic (
    p_status      IN  VARCHAR2 DEFAULT NULL,
    p_min_balance IN  NUMBER   DEFAULT NULL,
    p_sort_col    IN  VARCHAR2 DEFAULT 'ACCOUNT_ID',
    p_sort_dir    IN  VARCHAR2 DEFAULT 'ASC',
    p_match_count OUT NUMBER
)
IS
    TYPE t_acc_tab IS TABLE OF accounts%ROWTYPE;
    v_accounts   t_acc_tab;
    v_status     accounts.status%TYPE;
    v_sort_col   VARCHAR2(30);
    v_sort_dir   VARCHAR2(4);
    v_count_sql  VARCHAR2(500);
    v_query_sql  VARCHAR2(1000);
BEGIN
    -- 1. Allowlist validation for dynamic identifiers (prevents SQL injection)
    v_sort_col := UPPER(TRIM(NVL(p_sort_col, 'ACCOUNT_ID')));
    IF v_sort_col NOT IN ('ACCOUNT_ID', 'HOLDER_NAME', 'BALANCE', 'CREATED_AT') THEN
        RAISE_APPLICATION_ERROR(-20012, 'Invalid sort column: ' || p_sort_col);
    END IF;

    v_sort_dir := UPPER(TRIM(NVL(p_sort_dir, 'ASC')));
    IF v_sort_dir NOT IN ('ASC', 'DESC') THEN
        RAISE_APPLICATION_ERROR(-20012, 'Invalid sort direction: ' || p_sort_dir);
    END IF;

    v_status := UPPER(TRIM(p_status));

    -- 2. Dynamic scalar COUNT query using bind variables
    v_count_sql :=
        'SELECT COUNT(*) FROM accounts ' ||
        'WHERE status = COALESCE(:b_status, status) ' ||
        'AND balance >= COALESCE(:b_min_bal, balance)';

    EXECUTE IMMEDIATE v_count_sql
       INTO p_match_count
      USING v_status, p_min_balance;

    -- 3. Dynamic multi-row query using EXECUTE IMMEDIATE + BULK COLLECT + USING
    v_query_sql :=
        'SELECT account_id, holder_name, account_type, balance, status, created_at ' ||
        'FROM accounts ' ||
        'WHERE status = COALESCE(:b_status, status) ' ||
        'AND balance >= COALESCE(:b_min_bal, balance) ' ||
        'ORDER BY ' || v_sort_col || ' ' || v_sort_dir;

    EXECUTE IMMEDIATE v_query_sql
       BULK COLLECT INTO v_accounts
      USING v_status, p_min_balance;

    DBMS_OUTPUT.PUT_LINE('--- Dynamic Search (Matches: ' || p_match_count ||
                         ', Sort: ' || v_sort_col || ' ' || v_sort_dir || ') ---');

    FOR i IN 1 .. v_accounts.COUNT LOOP
        DBMS_OUTPUT.PUT_LINE(
            'Account ' || v_accounts(i).account_id ||
            ' | ' || RPAD(v_accounts(i).holder_name, 14) ||
            ' | ' || RPAD(v_accounts(i).account_type, 7) ||
            ' | Balance: ' || TO_CHAR(v_accounts(i).balance, '9999990.00') ||
            ' | Status: ' || v_accounts(i).status
        );
    END LOOP;
END search_accounts_dynamic;
/

-- Quick check: find ACTIVE accounts with balance >= 2000 sorted by BALANCE DESC
SET SERVEROUTPUT ON;
DECLARE
    v_matches NUMBER;
BEGIN
    search_accounts_dynamic(
        p_status      => 'ACTIVE',
        p_min_balance => 2000,
        p_sort_col    => 'BALANCE',
        p_sort_dir    => 'DESC',
        p_match_count => v_matches
    );
END;
/
