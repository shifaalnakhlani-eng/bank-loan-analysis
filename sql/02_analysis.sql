USE BankLoanAnalysis_LendingClub;
SELECT * FROM dbo.PortfolioSummary;
SELECT * FROM dbo.OutcomeSummary ORDER BY outcome;
SELECT * FROM dbo.MonthlyPortfolio ORDER BY issue_month;
SELECT TOP (50) * FROM dbo.LoanDetail ORDER BY issue_month DESC, loan_id DESC;
SELECT purpose, COUNT_BIG(*) AS loans, SUM(funded) AS funded,
    SUM(repaid) AS repaid,
    100.0 * SUM(CASE WHEN outcome = 'Bad' THEN 1 ELSE 0 END) / COUNT_BIG(*) AS bad_pct
FROM dbo.LoanDetail GROUP BY purpose ORDER BY funded DESC;
