param([string]$Server = 'lpc:localhost')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
& sqlcmd -S $Server -E -C -b -i (Join-Path $root 'sql/01_database.sql')
if ($LASTEXITCODE) { throw 'SQL setup failed.' }
$connection = [System.Data.SqlClient.SqlConnection]::new()
$builder = [System.Data.SqlClient.SqlConnectionStringBuilder]::new()
$builder["Data Source"] = $Server
$builder["Initial Catalog"] = 'BankLoanAnalysis_LendingClub'
$builder["Integrated Security"] = $true
$builder["Encrypt"] = $true
$builder["TrustServerCertificate"] = $true
$connection.ConnectionString = $builder.ConnectionString
$connection.Open()
try {
    $csv = (Join-Path $root 'data/lendingclub_loans.csv').Replace("'", "''")
    $command = $connection.CreateCommand()
    $command.CommandText = @"
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DELETE FROM dbo.Loan;
BULK INSERT dbo.Loan FROM '$csv'
WITH (FORMAT='CSV', FIRSTROW=2, ROWTERMINATOR='0x0a', CHECK_CONSTRAINTS, MAXERRORS=0);
IF (SELECT COUNT_BIG(*) FROM dbo.Loan) <> 39717 THROW 50000, 'Unexpected row count.', 1;
COMMIT;
"@
    $command.ExecuteNonQuery() | Out-Null
    $queries = [ordered]@{
        detail = 'SELECT * FROM dbo.LoanDetail ORDER BY issue_month, loan_id'
        summary = 'SELECT * FROM dbo.PortfolioSummary'
        outcomes = 'SELECT * FROM dbo.OutcomeSummary ORDER BY outcome'
        monthly = 'SELECT * FROM dbo.MonthlyPortfolio ORDER BY issue_month'
        purpose = @"
SELECT purpose, COUNT_BIG(*) AS loans, SUM(funded) AS funded, SUM(repaid) AS repaid,
    100.0 * SUM(CASE WHEN outcome = 'Bad' THEN 1 ELSE 0 END) / COUNT_BIG(*) AS bad_pct
FROM dbo.LoanDetail GROUP BY purpose ORDER BY funded DESC;
"@
    }
    $culture = [Globalization.CultureInfo]::InvariantCulture
    foreach ($name in $queries.Keys) {
        $command.CommandText = $queries[$name]
        $reader = $command.ExecuteReader()
        $file = Join-Path $root "data/$name.csv"
        if ($name -eq 'detail') { $file = Join-Path $root 'data/.sql-detail.csv' }
        $writer = [IO.StreamWriter]::new($file, $false, [Text.UTF8Encoding]::new($false))
        $writer.NewLine = "`n"
        try {
            $writer.WriteLine(((0..($reader.FieldCount - 1) | ForEach-Object { $reader.GetName($_) }) -join ','))
            while ($reader.Read()) {
                $values = foreach ($index in 0..($reader.FieldCount - 1)) {
                    $value = $reader.GetValue($index)
                    if ($value -is [datetime]) { $value.ToString('yyyy-MM-dd', $culture) }
                    elseif ($value -is [DBNull]) { '' }
                    elseif ($value -is [IFormattable]) { $value.ToString($null, $culture) }
                    else { '"' + $value.Replace('"', '""') + '"' }
                }
                $writer.WriteLine(($values -join ','))
            }
        }
        finally {
            $writer.Dispose()
            $reader.Dispose()
        }
    }
}
finally {
    $connection.Dispose()
}
