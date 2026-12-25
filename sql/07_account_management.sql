-- ============================================================================
-- Step 7 (Feature 3): Account Management - Freeze and Unfreeze Accounts
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Allows bank staff/processes to temporarily lock a suspicious or inactive
--    account ('FROZEN') and re-enable it ('ACTIVE') without deleting data.
-- 2. Why needed in banking:
--    Protects customer funds during fraud investigation, KYC expiry, or disputes.
-- 3. Oracle SQL/PLSQL concepts used:
--    - Standalone stored procedures (freeze_account, unfreeze_account)
--    - %TYPE anchored declarations
--    - SELECT ... FOR UPDATE (row-level locking before status transition)
--    - IF / ELSIF state validation & RAISE_APPLICATION_ERROR (-20001, -20008)
--    - Transaction safety (NO internal COMMIT; caller controls COMMIT/ROLLBACK)
-- 4. How it executes:
--    Locks the target account row, verifies its current status, rejects invalid
--    or redundant transitions, and updates accounts.status.
-- 5. Expected output:
--    Procedures FREEZE_ACCOUNT and UNFREEZE_ACCOUNT created without errors.
-- 6. Interview questions:
--    Q1: Why do we avoid COMMIT inside reusable procedures like freeze_account?
--        Because the caller may be performing multiple steps in one atomic unit.
--    Q2: Why lock the row with FOR UPDATE before checking status?
--        To prevent two concurrent sessions from reading the same old status
--        and overwriting each other's update.
-- ============================================================================

CREATE OR REPLACE PROCEDURE freeze_account (
    p_account_id IN accounts.account_id%TYPE
)
IS
    v_current_status accounts.status%TYPE;
BEGIN
    IF p_account_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ID cannot be NULL.');
    END IF;

    -- Lock the row so no concurrent session changes status mid-check
    SELECT status
      INTO v_current_status
      FROM accounts
     WHERE account_id = p_account_id
       FOR UPDATE;

    -- Prevent invalid or redundant transitions
    IF v_current_status = 'FROZEN' THEN
        RAISE_APPLICATION_ERROR(-20008, 'Account ' || p_account_id || ' is already FROZEN.');
    ELSIF v_current_status = 'CLOSED' THEN
        RAISE_APPLICATION_ERROR(-20008, 'Closed account ' || p_account_id || ' cannot be frozen.');
    END IF;

    UPDATE accounts
       SET status = 'FROZEN'
     WHERE account_id = p_account_id;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
END freeze_account;
/

CREATE OR REPLACE PROCEDURE unfreeze_account (
    p_account_id IN accounts.account_id%TYPE
)
IS
    v_current_status accounts.status%TYPE;
BEGIN
    IF p_account_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ID cannot be NULL.');
    END IF;

    -- Lock the row before checking status
    SELECT status
      INTO v_current_status
      FROM accounts
     WHERE account_id = p_account_id
       FOR UPDATE;

    -- Only a FROZEN account can be unfrozen back to ACTIVE
    IF v_current_status = 'ACTIVE' THEN
        RAISE_APPLICATION_ERROR(-20008, 'Account ' || p_account_id || ' is already ACTIVE.');
    ELSIF v_current_status = 'CLOSED' THEN
        RAISE_APPLICATION_ERROR(-20008, 'Closed account ' || p_account_id || ' cannot be unfrozen.');
    END IF;

    UPDATE accounts
       SET status = 'ACTIVE'
     WHERE account_id = p_account_id;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
END unfreeze_account;
/
