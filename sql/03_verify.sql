USE BankLoanAnalysis_LendingClub;
SET NOCOUNT ON;

IF (SELECT COUNT_BIG(*) FROM dbo.Loan) <> 39717
    THROW 50001, 'Source count failed', 1;

IF EXISTS (
    SELECT 1 FROM dbo.PortfolioSummary
    WHERE loans <> good + bad + [open] OR good <> 32950 OR bad <> 5627 OR [open] <> 1140
       OR funded <> 434810325.00 OR repaid <> 482704393.923388
)
    THROW 50002, 'Portfolio source controls failed', 1;

IF (SELECT COUNT(*) FROM dbo.MonthlyPortfolio) <> 55
   OR (SELECT MIN(issue_month) FROM dbo.MonthlyPortfolio) <> '20070601'
   OR (SELECT MAX(issue_month) FROM dbo.MonthlyPortfolio) <> '20111201'
    THROW 50003, 'Origination calendar failed', 1;

IF EXISTS (
    SELECT 1 FROM dbo.PortfolioSummary s
    CROSS JOIN (SELECT SUM(loans) loans, SUM(funded) funded, SUM(repaid) repaid
                FROM dbo.MonthlyPortfolio) m
    CROSS JOIN (SELECT SUM(loans) loans, SUM(funded) funded, SUM(repaid) repaid
                FROM dbo.OutcomeSummary) o
    WHERE s.loans <> m.loans OR s.funded <> m.funded OR s.repaid <> m.repaid
       OR s.loans <> o.loans OR s.funded <> o.funded OR s.repaid <> o.repaid
)
    THROW 50004, 'Monthly or outcome rollup failed', 1;

IF EXISTS (
    SELECT 1 FROM dbo.MonthlyPortfolio
    WHERE issue_month = '20070601' AND
        (loans_mom_pct IS NOT NULL OR funded_mom_pct IS NOT NULL OR repaid_mom_pct IS NOT NULL
         OR interest_mom_pp IS NOT NULL OR dti_mom_pp IS NOT NULL)
)
    THROW 50005, 'Missing prior month handling failed', 1;

IF NOT EXISTS (
    SELECT 1 FROM dbo.MonthlyPortfolio
    WHERE issue_month = '20111201' AND loans = 2260 AND funded = 30898050.00
      AND ROUND(loans_mom_pct,2) = 1.66 AND ROUND(funded_mom_pct,2) = 9.94
)
    THROW 50006, 'December MoM control failed', 1;

SELECT 'SQL checks passed' AS result;
