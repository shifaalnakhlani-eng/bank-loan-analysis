# Bank Loan Analysis

This portfolio report follows **39,717 funded LendingClub loans** issued from June 2007 through December 2011. The analysis uses a local Microsoft SQL Server database, with Python reconciliation and reporting.

| Portfolio measure | Result |
| --- | ---: |
| Issued loans | 39,717 |
| Funded principal | $434,810,325.00 |
| Cumulative repayments | $482,704,393.92 |
| Average interest rate | 12.02% |
| Average DTI | 13.32% |
| Fully paid (Good) | 32,950 |
| Charged off (Bad) | 5,627 |
| Current (Open) | 1,140 |

## Dashboards

### Summary

![Summary with portfolio KPIs, outcome mix and latest-month changes](dashboards/summary.png)

### Overview

![Overview of monthly funded principal, top loan purposes and top states](dashboards/overview.png)

### Details

![Details showing 12 recent cohort records with financial and risk fields](dashboards/details.png)

The [Excel workbook](data/lendingclub_analysis.xlsx) includes KPI, outcome, monthly and filterable loan-detail sheets. The [executed Python notebook](analysis/loan_analysis.ipynb) walks through data checks, reconciliation and purpose analysis. See [business insights](docs/insights.md) for findings and interpretation.

## Data and metric definitions

The [LendingClub 2007–2011 archive on Kaggle](https://www.kaggle.com/datasets/imsparsh/lending-club-loan-dataset-2007-2011) is a public mirror listed as CC0. This project uses version 1, with archive SHA-256 `46990867e055e03e51fa7fa6dea5cf2fbd1d7d605d8115bf83b78b18f0a34492`. The [cleaned CSV](data/lendingclub_loans.csv) retains 12 analysis fields and all 39,717 source rows. It excludes member IDs, employer names, descriptions and ZIP codes.

- **Funded** is source `funded_amnt`. **Repayments** is source `total_pymnt`, cumulative receipts as of the archive snapshot, stored to six decimal places and displayed in USD.
- **Interest and DTI** are simple loan-level averages in percent units. DTI is debt-to-income at application.
- **Good, Bad and Open** are Fully Paid, Charged Off and Current, respectively. Portfolio shares divide by all funded loans. The file covers issued loans and cannot establish an application approval rate.
- **Monthly** groups loans by issue month. Repayments for a month represent cumulative receipts from that origination cohort. The source does not provide monthly cash flows.
- **MoM** uses relative percent changes for counts and dollars, and percentage-point differences for interest and DTI. A missing prior calendar month or a zero denominator leaves the relative change blank.

## Reproduce locally

Use Windows PowerShell 5.1, Python 3.10 or newer, and Microsoft SQL Server 2017 or newer with `sqlcmd`. The Windows login needs database creation rights on first run, write access to the project database, and permission to bulk import the repository CSV. These commands use the default local instance. Pass `-Server` to the loader and `-S` to `sqlcmd` for a different instance.

```powershell
python analysis/prepare_data.py C:\path\to\lending.zip
powershell -NoProfile -ExecutionPolicy Bypass -File sql/load_and_export.ps1
sqlcmd -S lpc:localhost -E -C -b -i sql/02_analysis.sql
sqlcmd -S lpc:localhost -E -C -b -i sql/03_verify.sql
python analysis/verify.py
powershell -NoProfile -ExecutionPolicy Bypass -File analysis/render_dashboards.ps1
python analysis/build_workbook.py
```

The cleaned CSV is already included. Preparation checks the archive fingerprint, row count, unique loan IDs, row domains and required values. [SQL setup](sql/01_database.sql) creates a dedicated `BankLoanAnalysis_LendingClub` database and four views. The PowerShell loader refreshes the loan table transactionally and exports the T-SQL results. The verification script compares each imported loan, all portfolio and outcome aggregates, all monthly cells, and purpose totals with independent decimal calculations. With the checked-in exports alone it verifies the aggregates without a database connection.
