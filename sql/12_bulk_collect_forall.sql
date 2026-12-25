-- ============================================================================
-- Step 12 (Advanced): Bulk Processing with BULK COLLECT and FORALL
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Applies batch interest updates to all ACTIVE SAVINGS accounts in bulk
--    instead of running one SQL UPDATE per row in a loop.
-- 2. Why needed in banking:
--    End-of-day (EOD) interest runs, monthly fee deductions, and batch payouts
--    process thousands/millions of accounts and require high performance.
-- 3. Oracle SQL/PLSQL concepts used:
--    - Context switching reduction (PL/SQL engine <-> SQL engine)
--    - BULK COLLECT with LIMIT 100 (bounds PGA memory usage)
--    - FORALL ... SAVE EXCEPTIONS (continues batch even if one row fails)
--    - SQL%BULK_ROWCOUNT and SQL%BULK_EXCEPTIONS
--    - PRAGMA EXCEPTION_INIT(-24381) for ORA-24381 (FORALL DML errors)
-- 4. How it executes:
--    Fetches ACTIVE SAVINGS account IDs in chunks of 100 via BULK COLLECT,
--    then issues a single bulk UPDATE per chunk using FORALL. The caller
--    controls COMMIT or ROLLBACK.
-- 5. Expected output:
--    Procedure APPLY_SAVINGS_INTEREST_BATCH created. When called in a test,
--    prints each updated account and total rows updated.
-- 6. Interview questions:
--    Q1: Why are BULK COLLECT and FORALL faster than a normal cursor FOR loop?
--        A row-by-row DML loop causes one PL/SQL-to-SQL context switch per row.
--        BULK COLLECT and FORALL bundle many rows into a single context switch.
--    Q2: Why use LIMIT with BULK COLLECT?
--        Loading millions of rows at once without LIMIT can exhaust PGA memory;
--        LIMIT 100/500/1000 processes data in safe memory-bounded chunks.
-- ============================================================================

CREATE OR REPLACE PROCEDURE apply_savings_interest_batch (
    p_rate_pct    IN  NUMBER DEFAULT 0.50,
    p_updated_cnt OUT NUMBER
)
IS
    TYPE t_acc_id_tab IS TABLE OF accounts.account_id%TYPE;
    v_acc_ids t_acc_id_tab;

    CURSOR c_savings_acc IS
        SELECT account_id
          FROM accounts
         WHERE status       = 'ACTIVE'
           AND account_type = 'SAVINGS'
         ORDER BY account_id;

    -- ORA-24381 is raised when FORALL ... SAVE EXCEPTIONS finishes with >= 1 error
    e_forall_dml_errors EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_forall_dml_errors, -24381);

    v_chunk_updated NUMBER := 0;
BEGIN
    IF p_rate_pct IS NULL OR p_rate_pct <= 0 OR p_rate_pct > 25 THEN
        RAISE_APPLICATION_ERROR(-20002, 'Interest rate must be between 0 and 25 percent.');
    END IF;

    p_updated_cnt := 0;

    OPEN c_savings_acc;
    LOOP
        -- Fetch at most 100 account IDs per round trip to keep PGA memory safe
        FETCH c_savings_acc BULK COLLECT INTO v_acc_ids LIMIT 100;
        EXIT WHEN v_acc_ids.COUNT = 0;

        BEGIN
            FORALL i IN 1 .. v_acc_ids.COUNT SAVE EXCEPTIONS
                UPDATE accounts
                   SET balance = ROUND(balance * (1 + (p_rate_pct / 100)), 2)
                 WHERE account_id = v_acc_ids(i);

            -- Inspect per-statement row counts from FORALL
            FOR i IN 1 .. v_acc_ids.COUNT LOOP
                v_chunk_updated := SQL%BULK_ROWCOUNT(i);
                p_updated_cnt   := p_updated_cnt + v_chunk_updated;
            END LOOP;

        EXCEPTION
            WHEN e_forall_dml_errors THEN
                FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
                    DBMS_OUTPUT.PUT_LINE(
                        'Bulk error on index ' || SQL%BULK_EXCEPTIONS(j).ERROR_INDEX ||
                        ' (ORA-' || SQL%BULK_EXCEPTIONS(j).ERROR_CODE || ')'
                    );
                END LOOP;
                RAISE;
        END;
    END LOOP;

    CLOSE c_savings_acc;
    DBMS_OUTPUT.PUT_LINE('[BULK] Applied ' || p_rate_pct || '% interest to ' || p_updated_cnt || ' ACTIVE SAVINGS account(s).');

EXCEPTION
    WHEN OTHERS THEN
        IF c_savings_acc%ISOPEN THEN
            CLOSE c_savings_acc;
        END IF;
        RAISE;
END apply_savings_interest_batch;
/
