-- ============================================================================
-- Step 4: Package Specification & Body (bank_pkg) with Savepoint & Rollback
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================

CREATE OR REPLACE PACKAGE bank_pkg AS
    -- Custom named exceptions mapped to Oracle user-defined error codes (-20001 to -20007)
    e_account_not_found  EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_account_not_found, -20001);

    e_invalid_amount     EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_invalid_amount, -20002);

    e_same_account       EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_same_account, -20003);

    e_unknown_sender     EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_unknown_sender, -20004);

    e_unknown_receiver   EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_unknown_receiver, -20005);

    e_inactive_account   EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_inactive_account, -20006);

    e_insufficient_funds EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_insufficient_funds, -20007);

    -- Public API
    FUNCTION get_balance (
        p_account_id IN accounts.account_id%TYPE
    ) RETURN accounts.balance%TYPE;

    PROCEDURE transfer (
        p_from_account IN accounts.account_id%TYPE,
        p_to_account   IN accounts.account_id%TYPE,
        p_amount       IN txns.amount%TYPE,
        p_remarks      IN txns.remarks%TYPE DEFAULT 'Fund Transfer'
    );
END bank_pkg;
/

CREATE OR REPLACE PACKAGE BODY bank_pkg AS

    -- Private helper (only visible inside bank_pkg): locks one account row and fetches balance & status
    PROCEDURE lock_account (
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
    END lock_account;

    FUNCTION get_balance (
        p_account_id IN accounts.account_id%TYPE
    ) RETURN accounts.balance%TYPE
    IS
        v_balance accounts.balance%TYPE;
    BEGIN
        SELECT balance
          INTO v_balance
          FROM accounts
         WHERE account_id = p_account_id;

        RETURN v_balance;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Account ' || p_account_id || ' does not exist.');
    END get_balance;

    PROCEDURE transfer (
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
    BEGIN
        -- Savepoint ensures any partial DML inside this procedure can be rolled back cleanly
        SAVEPOINT sp_before_transfer;

        -- 1. Validate amount
        IF p_amount IS NULL OR p_amount <= 0 THEN
            RAISE_APPLICATION_ERROR(-20002, 'Transfer amount must be greater than zero.');
        END IF;

        -- 2. Validate account IDs
        IF p_from_account IS NULL OR p_to_account IS NULL THEN
            RAISE_APPLICATION_ERROR(-20003, 'Both sender and receiver account IDs are required.');
        END IF;

        IF p_from_account = p_to_account THEN
            RAISE_APPLICATION_ERROR(-20003, 'Sender and receiver accounts cannot be the same.');
        END IF;

        -- 3. Lock accounts in deterministic ascending ID order to avoid deadlocks
        v_first_id  := LEAST(p_from_account, p_to_account);
        v_second_id := GREATEST(p_from_account, p_to_account);

        IF v_first_id = p_from_account THEN
            v_first_role  := 'SENDER';
            v_second_role := 'RECEIVER';
        ELSE
            v_first_role  := 'RECEIVER';
            v_second_role := 'SENDER';
        END IF;

        lock_account(v_first_id,  v_first_role,  v_first_bal,  v_first_status);
        lock_account(v_second_id, v_second_role, v_second_bal, v_second_status);

        IF p_from_account = v_first_id THEN
            v_from_balance := v_first_bal;
            v_from_status  := v_first_status;
            v_to_status    := v_second_status;
        ELSE
            v_from_balance := v_second_bal;
            v_from_status  := v_second_status;
            v_to_status    := v_first_status;
        END IF;

        -- 4. Validate account status
        IF v_from_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20006, 'Sender account ' || p_from_account || ' is ' || v_from_status || ' (must be ACTIVE).');
        END IF;

        IF v_to_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20006, 'Receiver account ' || p_to_account || ' is ' || v_to_status || ' (must be ACTIVE).');
        END IF;

        -- 5. Validate sufficient funds
        IF v_from_balance < p_amount THEN
            RAISE_APPLICATION_ERROR(
                -20007,
                'Insufficient balance in account ' || p_from_account ||
                '. Available: ' || v_from_balance || ', Requested: ' || p_amount
            );
        END IF;

        -- 6. Perform atomic debit, credit, and transaction insert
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

        COMMIT;

    EXCEPTION
        WHEN OTHERS THEN
            -- Undo any partial changes made after sp_before_transfer and release row locks
            ROLLBACK TO sp_before_transfer;
            -- Re-raise the original error so the caller knows why the transfer failed
            RAISE;
    END transfer;

END bank_pkg;
/
