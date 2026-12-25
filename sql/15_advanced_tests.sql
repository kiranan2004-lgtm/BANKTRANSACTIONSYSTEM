-- ============================================================================
-- Step 15: Comprehensive Test Suite for Upgraded Features (Steps 07 - 14)
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- Covers all required upgrade test scenarios:
--   1. Successful account freeze (and redundant freeze check)
--   2. Attempt to transfer FROM a frozen account
--   3. Attempt to transfer TO a frozen account
--   4. Successful account unfreeze (and unknown account check)
--   5. Transaction within daily limit
--   6. Transaction exceeding daily limit
--   7. Transaction history for a valid account
--   8. Transaction history for an unknown account
--   9. Monthly summary for an account + account with no transactions
--  10. Cursor report with valid, zero-txn, and invalid accounts
--  11. Bulk processing (BULK COLLECT + FORALL), Dynamic SQL (+ injection block),
--      and Analytical query checks
-- ============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_passed         NUMBER := 0;
    v_failed         NUMBER := 0;
    v_status         accounts.status%TYPE;
    v_bal_before     accounts.balance%TYPE;
    v_bal_after      accounts.balance%TYPE;
    v_cnt            NUMBER;
    v_txn_cnt        NUMBER;
    v_debit_tot      NUMBER;
    v_credit_tot     NUMBER;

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
    DBMS_OUTPUT.PUT_LINE('=== Starting Advanced Bank System Tests (Steps 07 - 14) ===');

    -- ------------------------------------------------------------------------
    -- Test 1: Successful account freeze (Account 1003) + duplicate freeze guard
    -- ------------------------------------------------------------------------
    freeze_account(1003);
    COMMIT;

    SELECT status INTO v_status FROM accounts WHERE account_id = 1003;
    IF v_status = 'FROZEN' THEN
        BEGIN
            freeze_account(1003);
            record_fail('Test 1 (Account Freeze)', 'Repeated freeze should have raised -20008.');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -20008 THEN
                    record_pass('Test 1 (Account Freeze)', '1003 is FROZEN; repeated freeze blocked (' || SQLCODE || ')');
                ELSE
                    record_fail('Test 1 (Account Freeze)', 'Unexpected error on repeat freeze: ' || SQLERRM);
                END IF;
        END;
    ELSE
        record_fail('Test 1 (Account Freeze)', 'Expected FROZEN, got ' || v_status);
    END IF;

    -- ------------------------------------------------------------------------
    -- Test 2: Attempt to transfer FROM a frozen account (1003 -> 1002)
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(1003, 1002, 100.00, 'Test 2: Transfer from frozen');
        record_fail('Test 2 (Transfer FROM Frozen)', 'Expected e_inactive_account (-20006).');
    EXCEPTION
        WHEN bank_pkg.e_inactive_account THEN
            record_pass('Test 2 (Transfer FROM Frozen)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 2 (Transfer FROM Frozen)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 3: Attempt to transfer TO a frozen account (1001 -> 1003)
    -- ------------------------------------------------------------------------
    BEGIN
        bank_pkg.transfer(1001, 1003, 100.00, 'Test 3: Transfer to frozen');
        record_fail('Test 3 (Transfer TO Frozen)', 'Expected e_inactive_account (-20006).');
    EXCEPTION
        WHEN bank_pkg.e_inactive_account THEN
            record_pass('Test 3 (Transfer TO Frozen)', SQLERRM);
        WHEN OTHERS THEN
            record_fail('Test 3 (Transfer TO Frozen)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 4: Successful account unfreeze (1003) + unknown account guard
    -- ------------------------------------------------------------------------
    unfreeze_account(1003);
    COMMIT;

    SELECT status INTO v_status FROM accounts WHERE account_id = 1003;
    IF v_status = 'ACTIVE' THEN
        BEGIN
            freeze_account(9999);
            record_fail('Test 4 (Account Unfreeze)', 'Unknown account should have raised -20001.');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -20001 THEN
                    record_pass('Test 4 (Account Unfreeze)', '1003 restored to ACTIVE; unknown account blocked (-20001)');
                ELSE
                    record_fail('Test 4 (Account Unfreeze)', 'Unexpected error on unknown account: ' || SQLERRM);
                END IF;
        END;
    ELSE
        record_fail('Test 4 (Account Unfreeze)', 'Expected ACTIVE, got ' || v_status);
    END IF;

    -- ------------------------------------------------------------------------
    -- Test 5: Transaction within daily limit (1003 -> 1002, 2000.00 <= 15000.00)
    -- ------------------------------------------------------------------------
    v_bal_before := bank_pkg.get_balance(1003);
    bank_limit_pkg.transfer_with_limit(1003, 1002, 2000.00, 'Test 5: Within daily limit');
    COMMIT;

    v_bal_after := bank_pkg.get_balance(1003);
    IF v_bal_after = v_bal_before - 2000.00 THEN
        record_pass('Test 5 (Within Daily Limit)',
                    '1003 balance=' || v_bal_after ||
                    ', today total=' || bank_limit_pkg.get_today_transfer_total(1003));
    ELSE
        record_fail('Test 5 (Within Daily Limit)', 'Expected ' || (v_bal_before - 2000.00) || ', got ' || v_bal_after);
    END IF;

    -- ------------------------------------------------------------------------
    -- Test 6: Transaction exceeding daily limit (1003 -> 1002, 14000.00)
    --         1003 already used >= 2000 today; + 14000 exceeds 15000 limit
    -- ------------------------------------------------------------------------
    v_bal_before := bank_pkg.get_balance(1003);
    BEGIN
        bank_limit_pkg.transfer_with_limit(1003, 1002, 14000.00, 'Test 6: Exceeds daily limit');
        record_fail('Test 6 (Exceeds Daily Limit)', 'Expected e_daily_limit_exceeded (-20010).');
    EXCEPTION
        WHEN bank_limit_pkg.e_daily_limit_exceeded THEN
            IF bank_pkg.get_balance(1003) = v_bal_before THEN
                record_pass('Test 6 (Exceeds Daily Limit)', SQLERRM);
            ELSE
                record_fail('Test 6 (Exceeds Daily Limit)', 'Balance changed despite rollback!');
            END IF;
        WHEN OTHERS THEN
            record_fail('Test 6 (Exceeds Daily Limit)', 'Wrong error: ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- Test 7: Transaction history for a valid account (1001)
    -- ------------------------------------------------------------------------
    get_transaction_history(1001, TRUNC(SYSDATE) - 30, TRUNC(SYSDATE));
    record_pass('Test 7 (Valid History)', 'Retrieved transaction history for Account 1001.');

    -- ------------------------------------------------------------------------
    -- Test 8: Transaction history for an unknown account (9999)
    -- ------------------------------------------------------------------------
    BEGIN
        get_transaction_history(9999, TRUNC(SYSDATE) - 30, TRUNC(SYSDATE));
        record_fail('Test 8 (Unknown History)', 'Expected -20001 for unknown account.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20001 THEN
                record_pass('Test 8 (Unknown History)', SQLERRM);
            ELSE
                record_fail('Test 8 (Unknown History)', 'Wrong error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- Test 9: Monthly summary for active account (1001) & zero-txn account (1004)
    -- ------------------------------------------------------------------------
    SELECT SUM(total_transactions), SUM(monthly_debit_total), SUM(monthly_credit_total)
      INTO v_txn_cnt, v_debit_tot, v_credit_tot
      FROM v_monthly_transaction_summary
     WHERE account_id = 1001;

    IF v_txn_cnt >= 2 THEN
        record_pass('Test 9a (Monthly Summary Valid)',
                    '1001 txns=' || v_txn_cnt || ', debits=' || v_debit_tot || ', credits=' || v_credit_tot);
    ELSE
        record_fail('Test 9a (Monthly Summary Valid)', 'Expected >= 2 txns for 1001, got ' || v_txn_cnt);
    END IF;

    SELECT total_transactions, monthly_debit_total, monthly_credit_total
      INTO v_txn_cnt, v_debit_tot, v_credit_tot
      FROM v_monthly_transaction_summary
     WHERE account_id = 1004;

    IF v_txn_cnt = 0 AND v_debit_tot = 0 AND v_credit_tot = 0 THEN
        record_pass('Test 9b (Monthly Summary Zero Txns)', '1004 shows 0 txns, 0 debit, 0 credit.');
    ELSE
        record_fail('Test 9b (Monthly Summary Zero Txns)', 'Unexpected summary values for 1004.');
    END IF;

    -- ------------------------------------------------------------------------
    -- Test 10: Cursor report (valid, zero-txn, invalid) + cursor types demo
    -- ------------------------------------------------------------------------
    generate_cursor_txn_report(1001);
    generate_cursor_txn_report(1004);
    demo_cursor_types(1001);

    BEGIN
        generate_cursor_txn_report(9999);
        record_fail('Test 10 (Cursor Report Invalid)', 'Expected -20001 for unknown account.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20001 THEN
                record_pass('Test 10 (Cursor Report)', 'Valid, zero-txn (1004), and invalid (9999) verified.');
            ELSE
                record_fail('Test 10 (Cursor Report)', 'Wrong error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- Test 11: Bulk processing (BULK COLLECT + FORALL) rolled back cleanly
    -- ------------------------------------------------------------------------
    SAVEPOINT sp_before_bulk_test;
    apply_savings_interest_batch(0.50, v_cnt);
    IF v_cnt >= 2 THEN
        record_pass('Test 11 (BULK COLLECT & FORALL)', 'Updated ' || v_cnt || ' ACTIVE SAVINGS accounts (rolled back after check).');
    ELSE
        record_fail('Test 11 (BULK COLLECT & FORALL)', 'Expected >= 2 rows updated, got ' || v_cnt);
    END IF;
    ROLLBACK TO sp_before_bulk_test;

    -- ------------------------------------------------------------------------
    -- Test 12: Dynamic SQL search + SQL injection defense
    -- ------------------------------------------------------------------------
    search_accounts_dynamic('ACTIVE', 1000, 'BALANCE', 'DESC', v_cnt);
    IF v_cnt >= 3 THEN
        BEGIN
            search_accounts_dynamic('ACTIVE', 1000, 'BALANCE; DROP TABLE accounts--', 'ASC', v_cnt);
            record_fail('Test 12 (Dynamic SQL Injection Guard)', 'Malicious sort column was not blocked.');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -20012 THEN
                    record_pass('Test 12 (Dynamic SQL)', 'Search returned ' || v_cnt || ' rows; injection attempt blocked (-20012).');
                ELSE
                    record_fail('Test 12 (Dynamic SQL)', 'Unexpected error: ' || SQLERRM);
                END IF;
        END;
    ELSE
        record_fail('Test 12 (Dynamic SQL)', 'Expected >= 3 active accounts, got ' || v_cnt);
    END IF;

    -- ------------------------------------------------------------------------
    -- Test 13: Analytical query check (ROW_NUMBER, RANK, DENSE_RANK, SUM OVER)
    -- ------------------------------------------------------------------------
    SELECT COUNT(*)
      INTO v_cnt
      FROM (
          SELECT account_id,
                 ROW_NUMBER() OVER (ORDER BY balance DESC) AS rn,
                 RANK()       OVER (ORDER BY balance DESC) AS rnk,
                 DENSE_RANK() OVER (ORDER BY balance DESC) AS drnk,
                 SUM(balance) OVER ()                      AS bank_total_bal
            FROM accounts
      );

    IF v_cnt >= 4 THEN
        record_pass('Test 13 (Analytical Functions)', 'Analytical ranking & window SUM() returned ' || v_cnt || ' account rows.');
    ELSE
        record_fail('Test 13 (Analytical Functions)', 'Unexpected row count: ' || v_cnt);
    END IF;

    DBMS_OUTPUT.PUT_LINE('=== Advanced Test Summary: ' || v_passed || ' PASSED, ' || v_failed || ' FAILED ===');
END;
/
