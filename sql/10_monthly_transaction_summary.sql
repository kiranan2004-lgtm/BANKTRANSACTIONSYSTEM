-- ============================================================================
-- Step 10 (Feature 4): Monthly Transaction Summary Report
-- Project: Bank Transaction System (Oracle SQL & PL/SQL)
-- ============================================================================
--
-- BEGINNER GUIDE & INTERVIEW NOTES
-- 1. Problem solved:
--    Produces an account-wise, month-wise financial summary showing debit
--    totals, credit totals, transaction counts, and opening/closing balances,
--    including accounts that have zero transactions.
-- 2. Why needed in banking:
--    Used for monthly customer statements, reconciliation, and MIS reporting.
-- 3. Oracle SQL/PLSQL concepts used:
--    - CTEs (WITH clause)
--    - LEFT JOIN (preserves accounts with zero transactions)
--    - EXTRACT(YEAR FROM ...) and EXTRACT(MONTH FROM ...)
--    - GROUP BY, SUM(), COUNT(s.txn_id), NVL()
--    - Window SUM() OVER() to roll back current balance into monthly opening
--      and closing balances
-- 4. How it executes:
--    Aggregates monthly debits/credits per account, left-joins back to ACCOUNTS
--    so accounts without transactions appear with zeros, then derives monthly
--    closing & opening balances backwards from ACCOUNTS.BALANCE.
--    Note: Opening/closing balance derivation assumes ACCOUNTS.BALANCE reflects
--    the cumulative result of recorded TXNS history.
-- 5. Expected output:
--    View V_MONTHLY_TRANSACTION_SUMMARY created and sample summary rows shown
--    for all accounts (including Account 1004 with 0 transactions).
-- 6. Interview questions:
--    Q1: Why use COUNT(s.txn_id) instead of COUNT(*) after a LEFT JOIN?
--        Because an account with 0 transactions still produces 1 NULL-padded
--        row in a LEFT JOIN; COUNT(*) returns 1, while COUNT(s.txn_id) returns 0.
--    Q2: What is the difference between WHERE and HAVING?
--        WHERE filters rows BEFORE GROUP BY; HAVING filters groups AFTER GROUP BY.
-- ============================================================================

CREATE OR REPLACE VIEW v_monthly_transaction_summary AS
WITH monthly_flows AS (
    SELECT s.account_id,
           EXTRACT(YEAR  FROM s.txn_date) AS txn_year,
           EXTRACT(MONTH FROM s.txn_date) AS txn_month,
           SUM(CASE WHEN s.entry_type = 'DEBIT'  THEN s.amount ELSE 0 END) AS debit_total,
           SUM(CASE WHEN s.entry_type = 'CREDIT' THEN s.amount ELSE 0 END) AS credit_total,
           COUNT(s.txn_id)                                                 AS txn_count
      FROM v_account_statement s
     WHERE s.status = 'SUCCESS'
     GROUP BY s.account_id,
              EXTRACT(YEAR  FROM s.txn_date),
              EXTRACT(MONTH FROM s.txn_date)
),
account_months AS (
    SELECT a.account_id,
           a.holder_name,
           a.status                          AS account_status,
           a.balance                         AS current_balance,
           m.txn_year,
           m.txn_month,
           NVL(m.debit_total,  0)            AS monthly_debit_total,
           NVL(m.credit_total, 0)            AS monthly_credit_total,
           NVL(m.txn_count,    0)            AS total_transactions,
           NVL(m.credit_total, 0) - NVL(m.debit_total, 0) AS net_change
      FROM accounts a
      LEFT JOIN monthly_flows m
        ON m.account_id = a.account_id
)
SELECT account_id,
       holder_name,
       account_status,
       txn_year,
       txn_month,
       monthly_debit_total,
       monthly_credit_total,
       total_transactions,
       -- Derive closing balance by subtracting net changes from strictly future months
       current_balance - NVL(
           SUM(net_change) OVER (
               PARTITION BY account_id
               ORDER BY txn_year, txn_month
               ROWS BETWEEN 1 FOLLOWING AND UNBOUNDED FOLLOWING
           ),
           0
       ) AS monthly_closing_balance,
       -- Opening balance = closing balance minus this month's net change
       (current_balance - NVL(
           SUM(net_change) OVER (
               PARTITION BY account_id
               ORDER BY txn_year, txn_month
               ROWS BETWEEN 1 FOLLOWING AND UNBOUNDED FOLLOWING
           ),
           0
       )) - net_change AS monthly_opening_balance
  FROM account_months;

-- Query the monthly summary ordered by account and month
SELECT account_id,
       holder_name,
       txn_year,
       txn_month,
       monthly_opening_balance,
       monthly_debit_total,
       monthly_credit_total,
       total_transactions,
       monthly_closing_balance
  FROM v_monthly_transaction_summary
 ORDER BY account_id, txn_year NULLS LAST, txn_month NULLS LAST;
