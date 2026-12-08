IF DB_ID(N'BankLoanAnalysis_LendingClub') IS NULL
    CREATE DATABASE BankLoanAnalysis_LendingClub;
GO
USE BankLoanAnalysis_LendingClub;
GO
IF OBJECT_ID(N'dbo.Loan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Loan (
        loan_id bigint NOT NULL PRIMARY KEY,
        issue_month date NOT NULL CHECK (DAY(issue_month) = 1),
        funded decimal(14,2) NOT NULL CHECK (funded > 0),
        repaid decimal(17,6) NOT NULL CHECK (repaid >= 0),
        interest_pct decimal(8,4) NOT NULL CHECK (interest_pct BETWEEN 0 AND 100),
        dti_pct decimal(8,4) NOT NULL CHECK (dti_pct >= 0),
        loan_status varchar(20) NOT NULL CHECK (loan_status IN ('Fully Paid','Current','Charged Off')),
        term_months smallint NOT NULL CHECK (term_months IN (36,60)),
        grade char(1) NOT NULL CHECK (grade IN ('A','B','C','D','E','F','G')),
        purpose varchar(40) NOT NULL,
        state char(2) NOT NULL,
        home_ownership varchar(16) NOT NULL
    );
END;
GO
CREATE OR ALTER VIEW dbo.LoanDetail AS
SELECT *, CASE loan_status WHEN 'Fully Paid' THEN 'Good'
    WHEN 'Charged Off' THEN 'Bad' ELSE 'Open' END AS outcome
FROM dbo.Loan;
GO
CREATE OR ALTER VIEW dbo.PortfolioSummary AS
SELECT COUNT_BIG(*) AS loans, SUM(funded) AS funded, SUM(repaid) AS repaid,
    AVG(interest_pct) AS interest_pct, AVG(dti_pct) AS dti_pct,
    COUNT_BIG(CASE WHEN outcome = 'Good' THEN 1 END) AS good,
    COUNT_BIG(CASE WHEN outcome = 'Bad' THEN 1 END) AS bad,
    COUNT_BIG(CASE WHEN outcome = 'Open' THEN 1 END) AS [open],
    100.0 * COUNT_BIG(CASE WHEN outcome = 'Good' THEN 1 END) / NULLIF(COUNT_BIG(*),0) AS good_pct,
    100.0 * COUNT_BIG(CASE WHEN outcome = 'Bad' THEN 1 END) / NULLIF(COUNT_BIG(*),0) AS bad_pct
FROM dbo.LoanDetail;
GO
CREATE OR ALTER VIEW dbo.OutcomeSummary AS
SELECT outcome, COUNT_BIG(*) AS loans, SUM(funded) AS funded, SUM(repaid) AS repaid,
    AVG(interest_pct) AS interest_pct, AVG(dti_pct) AS dti_pct
FROM dbo.LoanDetail GROUP BY outcome;
GO
CREATE OR ALTER VIEW dbo.MonthlyPortfolio AS
WITH observed AS (
    SELECT issue_month, COUNT_BIG(*) AS loans, SUM(funded) AS funded, SUM(repaid) AS repaid,
        AVG(interest_pct) AS interest_pct, AVG(dti_pct) AS dti_pct,
        COUNT_BIG(CASE WHEN outcome = 'Good' THEN 1 END) AS good,
        COUNT_BIG(CASE WHEN outcome = 'Bad' THEN 1 END) AS bad,
        COUNT_BIG(CASE WHEN outcome = 'Open' THEN 1 END) AS [open]
    FROM dbo.LoanDetail GROUP BY issue_month
)
SELECT m.*,
    100.0 * (m.loans - p.loans) / NULLIF(p.loans,0) AS loans_mom_pct,
    100.0 * (m.funded - p.funded) / NULLIF(p.funded,0) AS funded_mom_pct,
    100.0 * (m.repaid - p.repaid) / NULLIF(p.repaid,0) AS repaid_mom_pct,
    m.interest_pct - p.interest_pct AS interest_mom_pp,
    m.dti_pct - p.dti_pct AS dti_mom_pp
FROM observed m
LEFT JOIN observed p ON p.issue_month = DATEADD(month,-1,m.issue_month);
GO
