-- ============================================================================
-- Step 14 (Advanced): Analytical & Window Functions (+ Optional DBMS_SCHEDULER)
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Answers ranking, latest-transaction-per-account, and running-total
--    questions in single SQL queries without slow self-joins or PL/SQL loops.
-- 2. Why needed in banking:
--    Powers wealth-tier ranking, fraud velocity checks, running ledger
--    balances, and automated nightly batch scheduling.
-- 3. Oracle SQL/PLSQL concepts used:
--    - ROW_NUMBER(), RANK(), DENSE_RANK() with PARTITION BY & ORDER BY
--    - SUM() OVER (PARTITION BY ... ORDER BY ... ROWS BETWEEN ...)
--    - SUM() OVER () for grand-total percentage calculations
--    - Optional DBMS_SCHEDULER.CREATE_JOB template for automated EOD jobs
-- 4. How it executes:
--    Runs read-only analytical SELECT statements over ACCOUNTS and
--    V_ACCOUNT_STATEMENT. The DBMS_SCHEDULER block at the bottom is optional
--    and depends on the schema having the CREATE JOB system privilege.
-- 5. Expected output:
--    Three analytical result sets (balance rankings, latest transaction per
--    account, and running cash flow per account).
-- 6. Interview questions:
--    Q1: Explain the difference between ROW_NUMBER(), RANK(), and DENSE_RANK().
--        For tied values (e.g. two accounts with 5000):
--        - ROW_NUMBER() assigns unique sequential numbers (1, 2, 3, 4)
--        - RANK() leaves gaps after ties (1, 2, 2, 4)
--        - DENSE_RANK() leaves NO gaps after ties (1, 2, 2, 3)
--    Q2: How is GROUP BY different from SUM() OVER (PARTITION BY ...)?
--        GROUP BY collapses rows into one row per group; window functions
--        keep every detail row intact while adding the aggregate alongside it.
-- ============================================================================

-- 1. Ranking accounts by balance overall and within each account_type
SELECT account_id,
       holder_name,
       account_type,
       balance,
       ROW_NUMBER() OVER (ORDER BY balance DESC, account_id)                   AS overall_row_num,
       RANK()       OVER (ORDER BY balance DESC)                               AS overall_rank,
       DENSE_RANK() OVER (ORDER BY balance DESC)                               AS overall_dense_rank,
       RANK()       OVER (PARTITION BY account_type ORDER BY balance DESC)     AS type_rank
  FROM accounts
 ORDER BY overall_row_num;

-- 2. Latest transaction per account using ROW_NUMBER() + CTE
WITH ranked_txns AS (
    SELECT account_id,
           holder_name,
           txn_id,
           txn_date,
           entry_type,
           counterparty_account_id,
           amount,
           remarks,
           ROW_NUMBER() OVER (
               PARTITION BY account_id
               ORDER BY txn_date DESC, txn_id DESC
           ) AS rn
      FROM v_account_statement
)
SELECT account_id,
       holder_name,
       txn_id       AS latest_txn_id,
       txn_date     AS latest_txn_date,
       entry_type,
       counterparty_account_id,
       amount,
       remarks
  FROM ranked_txns
 WHERE rn = 1
 ORDER BY account_id;

-- 3. Running cumulative cash flow & share of total bank volume using SUM() OVER()
SELECT account_id,
       txn_id,
       txn_date,
       entry_type,
       signed_amount,
       SUM(signed_amount) OVER (
           PARTITION BY account_id
           ORDER BY txn_date, txn_id
           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS running_net_flow,
       SUM(amount) OVER (PARTITION BY account_id) AS account_total_volume,
       ROUND(
           (amount * 100) / NULLIF(SUM(amount) OVER (), 0),
           2
       ) AS pct_of_bank_volume
  FROM v_account_statement
 ORDER BY account_id, txn_date, txn_id;

-- ============================================================================
-- 4. OPTIONAL: DBMS_SCHEDULER Nightly Job Example
-- ============================================================================
-- NOTE: Requires the CREATE JOB system privilege (often disabled in FreeSQL
-- or restricted Oracle XE accounts, which raises ORA-27486). Run only if your
-- schema has CREATE JOB privilege.
--
-- BEGIN
--     DBMS_SCHEDULER.CREATE_JOB (
--         job_name        => 'JOB_NIGHTLY_SAVINGS_INTEREST',
--         job_type        => 'PLSQL_BLOCK',
--         job_action      => 'DECLARE v_cnt NUMBER; BEGIN apply_savings_interest_batch(0.05, v_cnt); COMMIT; END;',
--         start_date      => SYSTIMESTAMP,
--         repeat_interval => 'FREQ=DAILY; BYHOUR=23; BYMINUTE=55; BYSECOND=0',
--         enabled         => FALSE, -- Keep FALSE until verified in UAT
--         comments        => 'Nightly batch interest credit for ACTIVE SAVINGS accounts'
--     );
-- END;
-- /
-- To inspect or clean up later:
-- SELECT job_name, enabled, state FROM user_scheduler_jobs;
-- EXEC DBMS_SCHEDULER.DROP_JOB('JOB_NIGHTLY_SAVINGS_INTEREST');
