-- ============================================================================
-- Step 3: Standalone Procedure - transfer (Validation + Row Locking)
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================

CREATE OR REPLACE PROCEDURE transfer (
    p_from_account IN accounts.account_id%TYPE,
    p_to_account   IN accounts.account_id%TYPE,
    p_amount       IN txns.amount%TYPE,
    p_remarks      IN txns.remarks%TYPE DEFAULT 'Fund Transfer'
)
IS
    v_first_id      accounts.account_id%TYPE;
    v_second_id     accounts.account_id%TYPE;
    v_first_bal     accounts.balance%TYPE;
    v_first_status  accounts.status%TYPE;
    v_second_bal    accounts.balance%TYPE;
    v_second_status accounts.status%TYPE;
    v_from_balance  accounts.balance%TYPE;
    v_from_status   accounts.status%TYPE;
    v_to_status     accounts.status%TYPE;
BEGIN
    -- 1. Validate transfer amount
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE_APPLICATION_ERROR(-20002, 'Transfer amount must be greater than zero.');
    END IF;

    -- 2. Validate sender and receiver are provided and not the same account
    IF p_from_account IS NULL OR p_to_account IS NULL THEN
        RAISE_APPLICATION_ERROR(-20003, 'Both sender and receiver account IDs are required.');
    END IF;

    IF p_from_account = p_to_account THEN
        RAISE_APPLICATION_ERROR(-20003, 'Sender and receiver accounts cannot be the same.');
    END IF;

    -- 3. Lock rows in ascending account_id order to prevent deadlocks
    --    (e.g., if Session A locks 1001->1002 and Session B locks 1002->1001)
    v_first_id  := LEAST(p_from_account, p_to_account);
    v_second_id := GREATEST(p_from_account, p_to_account);

    BEGIN
        SELECT balance, status
          INTO v_first_bal, v_first_status
          FROM accounts
         WHERE account_id = v_first_id
           FOR UPDATE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            IF v_first_id = p_from_account THEN
                RAISE_APPLICATION_ERROR(-20004, 'Sender account ' || p_from_account || ' does not exist.');
            ELSE
                RAISE_APPLICATION_ERROR(-20005, 'Receiver account ' || p_to_account || ' does not exist.');
            END IF;
    END;

    BEGIN
        SELECT balance, status
          INTO v_second_bal, v_second_status
          FROM accounts
         WHERE account_id = v_second_id
           FOR UPDATE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            IF v_second_id = p_from_account THEN
                RAISE_APPLICATION_ERROR(-20004, 'Sender account ' || p_from_account || ' does not exist.');
            ELSE
                RAISE_APPLICATION_ERROR(-20005, 'Receiver account ' || p_to_account || ' does not exist.');
            END IF;
    END;

    -- Map locked values back to sender and receiver
    IF p_from_account = v_first_id THEN
        v_from_balance := v_first_bal;
        v_from_status  := v_first_status;
        v_to_status    := v_second_status;
    ELSE
        v_from_balance := v_second_bal;
        v_from_status  := v_second_status;
        v_to_status    := v_first_status;
    END IF;

    -- 4. Validate both accounts are ACTIVE
    IF v_from_status <> 'ACTIVE' THEN
        RAISE_APPLICATION_ERROR(-20006, 'Sender account ' || p_from_account || ' is ' || v_from_status || ' (must be ACTIVE).');
    END IF;

    IF v_to_status <> 'ACTIVE' THEN
        RAISE_APPLICATION_ERROR(-20006, 'Receiver account ' || p_to_account || ' is ' || v_to_status || ' (must be ACTIVE).');
    END IF;

    -- 5. Check sufficient funds
    IF v_from_balance < p_amount THEN
        RAISE_APPLICATION_ERROR(
            -20007,
            'Insufficient balance in account ' || p_from_account ||
            '. Available: ' || v_from_balance || ', Requested: ' || p_amount
        );
    END IF;

    -- 6. Debit sender, credit receiver, and log the transaction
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
END transfer;
/
