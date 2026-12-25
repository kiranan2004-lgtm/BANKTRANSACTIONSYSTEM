-- ============================================================================
-- Step 6: Automated Test Script for bank_pkg, Trigger, and View
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_passed        NUMBER := 0;
    v_failed        NUMBER := 0;
    v_bal_1001      accounts.balance%TYPE;
    v_bal_1002      accounts.balance%TYPE;
    v_bal_before    accounts.balance%TYPE;
    v_audit_before  NUMBER;
    v_audit_after   NUMBER;

    PROCEDURE record_pass(p_name IN VARCHAR2, p_detail IN VARCHAR2) IS
    BEGIN
        v_passed := v_passed + 1;
        DBMS_OUTPUT.PUT_LINE('[PASS] ' || p_name || ' -> ' || p_detail);
    END record_pass;

    PROCEDURE record_fail(p_name IN VARCHAR2, p_detail IN VARCHAR2) IS
    BEGIN
        v_failed := v_failed + 1;
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || p_name || ' -> ' || p_detail);
    END record_fail;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Starting Bank Transaction System Tests ===');

    -- ------------------------------------------------------------------------
    -- Test 1: Successful transfer + balance check + audit trigger verification
    -- ------------------------------------------------------------------------
    v_bal_before := bank_pkg.get_balance(1001);
    SELECT COUNT(*) INTO v_audit_before FROM audit_log;

    bank_pkg.transfer(1001, 1002, 1500.00, 'Test 1: Valid transfer');

    v_bal_1001 := bank_pkg.get_balance(1001);
    v_bal_1002 := bank_pkg.get_balance(1002);
    SELECT COUNT(*) INTO v_audit_after FROM audit_log;

    IF v_bal_1001 = v_bal_before - 1500.00 AND v_audit_after = v_audit_before + 2 THEN
        record_pass('Test 1 (Valid Transfer)',
                    '1001 balance=' || v_bal_1001 || ', 1002 balance=' || v_bal_1002 ||
                    ', audit rows added=' || (v_audit_after - v_audit_before));
    ELSE
        record_fail('Test 1 (Valid Transfer)',
                    'Unexpected balance or audit count. 1001=' || v_bal_1001 ||
                    ', audit diff=' || (v_audit_after - v_audit_before));
    END IF;

    -- ------------------------------------------------------------------------
    -- Test 2: Insufficient balance
    -- ------------------------------------------------------------------------
    v_bal_before := bank_pkg.get_balance(1001);
    BEGIN
        bank_pkg.transfer(1001, 1002, 9999999.00, 'Test 2: Overdraft attempt');
        record_fail('Test 2 (Insufficient Balance)', 'Expected exception but transfer succeeded.');
    EXCEPTION
        WHEN bank_pkg.e_insufficient_funds THEN
            IF bank_pkg.get_balance(1001) = v_bal_before THEN
                record_pass('Test 2 (Insufficient Balance)', SQLERRM);
            ELSE
                record_fail('Test 2 (Insufficient Balance)', 'Balance changed despite rollback!');
            END IF;
        WHEN OTHERS THEN
            record_fail('Test 2 (Insufficient Balance)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 3: Invalid amount (zero or negative)
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(1001, 1002, -500.00, 'Test 3: Negative amount');
        record_fail('Test 3 (Invalid Amount)', 'Expected exception for negative amount.');
    EXCEPTION
        WHEN bank_pkg.e_invalid_amount THEN
            record_pass('Test 3 (Invalid Amount)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 3 (Invalid Amount)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 4: Same account transfer
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(1001, 1001, 500.00, 'Test 4: Self transfer');
        record_fail('Test 4 (Same Account)', 'Expected exception for same account.');
    EXCEPTION
        WHEN bank_pkg.e_same_account THEN
            record_pass('Test 4 (Same Account)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 4 (Same Account)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 5: Unknown sender account
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(9999, 1002, 500.00, 'Test 5: Unknown sender');
        record_fail('Test 5 (Unknown Sender)', 'Expected exception for unknown sender.');
    EXCEPTION
        WHEN bank_pkg.e_unknown_sender THEN
            record_pass('Test 5 (Unknown Sender)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 5 (Unknown Sender)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 6: Unknown receiver account
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(1001, 8888, 500.00, 'Test 6: Unknown receiver');
        record_fail('Test 6 (Unknown Receiver)', 'Expected exception for unknown receiver.');
    EXCEPTION
        WHEN bank_pkg.e_unknown_receiver THEN
            record_pass('Test 6 (Unknown Receiver)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 6 (Unknown Receiver)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Bonus Test 7: Frozen account transfer (Account 1004 is FROZEN)
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(1004, 1002, 100.00, 'Test 7: Frozen sender');
        record_fail('Test 7 (Frozen Account)', 'Expected exception for frozen account.');
    EXCEPTION
        WHEN bank_pkg.e_inactive_account THEN
            record_pass('Test 7 (Frozen Account)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 7 (Frozen Account)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Bonus Test 8: get_balance for unknown account
    -- ------------------------------------------------------------------------
    BEGIN
        v_bal_1001 := bank_pkg.get_balance(9999);
        record_fail('Test 8 (Unknown get_balance)', 'Expected exception for unknown account.');
    EXCEPTION
        WHEN bank_pkg.e_account_not_found THEN
            record_pass('Test 8 (Unknown get_balance)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 8 (Unknown get_balance)', 'Wrong error: ' || SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('=== Test Summary: ' || v_passed || ' PASSED, ' || v_failed || ' FAILED ===');
END;
/

-- Inspect final state of accounts, statement view, and audit log
SELECT account_id, holder_name, balance, status FROM accounts ORDER BY account_id;
SELECT account_id, txn_id, entry_type, counterparty_account_id, signed_amount, remarks
  FROM v_account_statement
 WHERE account_id = 1001
 ORDER BY txn_date, txn_id;
SELECT audit_id, account_id, action_type, old_balance, new_balance, changed_by
  FROM audit_log
 ORDER BY audit_id;
