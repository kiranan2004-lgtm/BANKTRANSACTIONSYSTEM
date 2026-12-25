-- ============================================================================
-- Step 2: Standalone Function - get_balance
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================

CREATE OR REPLACE FUNCTION get_balance (
    p_account_id IN accounts.account_id%TYPE
) RETURN accounts.balance%TYPE
IS
    v_balance accounts.balance%TYPE;
BEGIN
    -- Look up the current balance for the given account ID
    SELECT balance
      INTO v_balance
      FROM accounts
     WHERE account_id = p_account_id;

    RETURN v_balance;

EXCEPTION
    -- Raised automatically by SELECT INTO when 0 rows match
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
END get_balance;
/

-- Quick check: fetch Aarav's balance (Account 1001)
SELECT get_balance(1001) AS aarav_balance FROM dual;
