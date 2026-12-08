$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('en-US')
$root = Split-Path $PSScriptRoot -Parent
$navy = '#102B43'
$ink = '#18334B'
$muted = '#547085'
$teal = '#087E80'
$blue = '#255ECC'
$coral = '#B74B40'
$paper = '#EDF4F8'
$brushes = @{}
$fonts = @{}

function Brush($hex) {
    if (!$brushes.ContainsKey($hex)) {
        $brushes[$hex] = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($hex))
    }
    $brushes[$hex]
}
function Box($x, $y, $width, $height, $color) {
    $script:g.FillRectangle((Brush $color), [single]$x, [single]$y, [single]$width, [single]$height)
}
function Label($value, $x, $y, $size, $color = $ink, [switch]$Bold) {
    $key = "$size/$Bold"
    if (!$fonts.ContainsKey($key)) {
        $style = if ($Bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
        $fonts[$key] = [Drawing.Font]::new('Segoe UI', [single]$size, $style, [Drawing.GraphicsUnit]::Pixel)
    }
    $script:g.DrawString([string]$value, $fonts[$key], (Brush $color), [single]$x, [single]$y)
}
function Line($x1, $y1, $x2, $y2, $color, $width = 1) {
    $pen = [Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml($color), [single]$width)
    try { $script:g.DrawLine($pen, [single]$x1, [single]$y1, [single]$x2, [single]$y2) }
    finally { $pen.Dispose() }
}
function Canvas($section, $title, $subtitle, $note) {
    $script:bitmap = [Drawing.Bitmap]::new(1500, 850)
    $script:g = [Drawing.Graphics]::FromImage($bitmap)
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    Box 0 0 1500 850 $paper
    Box 0 0 1500 184 $navy
    Box 52 32 26 3 '#72D1CB'
    Label 'LENDINGCLUB  /  US CONSUMER CREDIT  /  2007–2011' 86 23 16 '#B4E2E4' -Bold
    Label $section 1260 25 17 '#FFFFFF' -Bold
    Label $title 48 49 54 '#FFFFFF' -Bold
    Label $subtitle 54 123 22 '#CFDFEC'
    Label $note 53 812 15 $muted
}
function Panel($x, $y, $width, $height, $title) {
    Box $x $y $width $height '#FFFFFF'
    Label $title ($x+22) ($y+14) 23 $ink -Bold
}
function Save($name) {
    $script:g.Dispose()
    $script:bitmap.Save((Join-Path $root "dashboards/$name.png"), [Drawing.Imaging.ImageFormat]::Png)
    $script:bitmap.Dispose()
}
function Money($value) { '$' + ([decimal]$value).ToString('N0') }
function Millions($value) { '$' + ([decimal]$value / 1000000).ToString('N2') + 'M' }
function Rate($value) { ([decimal]$value).ToString('N2') + '%' }
function Change($value) { ([decimal]$value).ToString('+0.00;-0.00;0.00') + '%' }

$data = Join-Path $root 'data'
$summary = Import-Csv (Join-Path $data 'summary.csv')
$outcomes = Import-Csv (Join-Path $data 'outcomes.csv')
$months = Import-Csv (Join-Path $data 'monthly.csv')
$purposes = Import-Csv (Join-Path $data 'purpose.csv')
$loans = Import-Csv (Join-Path $data 'lendingclub_loans.csv')
$end = $months[-1]
$latest = ([datetime]$end.issue_month).ToString('MMMM yyyy')
$labels = [ordered]@{ Good='Fully Paid'; Bad='Charged Off'; Open='Current' }
$palette = @{ Good=$teal; Bad=$coral; Open='#708AA1' }
$note = 'Source: LendingClub public archive  |  USD  |  Loan outcomes and receipts as recorded in the archive'

Canvas 'SUMMARY' 'Portfolio performance' 'Funded principal, cumulative repayments and loan outcomes' $note
$cards = @(
    ,@('Issued loans', ([int]$summary.loans).ToString('N0'), 'Funded originations')
    ,@('Total funded', (Millions $summary.funded), 'Principal funded')
    ,@('Repayments', (Millions $summary.repaid), 'Cumulative receipts')
    ,@('Avg. interest', (Rate $summary.interest_pct), 'Loan-level mean')
    ,@('Avg. DTI', (Rate $summary.dti_pct), 'Loan-level mean')
)
for ($i=0; $i -lt $cards.Count; $i++) {
    $x = 52 + 282*$i
    Panel $x 209 268 128 $cards[$i][0]
    Label $cards[$i][1] ($x+21) 251 33 $navy -Bold
    Label $cards[$i][2] ($x+22) 298 15 $muted
}
Panel 52 360 1396 287 'Outcome mix at snapshot'
$x = 74
foreach ($key in $labels.Keys) {
    $row = $outcomes | Where-Object outcome -EQ $key
    $width = 1352 * [int]$row.loans / [int]$summary.loans
    Box $x 415 $width 20 $palette[$key]
    $x += $width
}
$headers = @('Outcome','Loans','Share','Funded','Repayments','Avg. interest','Avg. DTI')
$cols = @(84,345,486,635,845,1060,1263)
Box 74 453 1352 31 $navy
for ($i=0; $i -lt $cols.Count; $i++) { Label $headers[$i] $cols[$i] 457 17 '#FFFFFF' -Bold }
$y = 489
foreach ($key in $labels.Keys) {
    $row = $outcomes | Where-Object outcome -EQ $key
    Box 74 $y 1352 43 $paper
    $cells = @("$key  /  $($labels[$key])", ([int]$row.loans).ToString('N0'),
               (Rate (100 * [int]$row.loans / [int]$summary.loans)), (Millions $row.funded),
               (Millions $row.repaid), (Rate $row.interest_pct), (Rate $row.dti_pct))
    for ($i=0; $i -lt $cols.Count; $i++) { Label $cells[$i] $cols[$i] ($y+9) 17 }
    $y += 47
}
Panel 52 671 1396 109 "Latest origination month  |  $latest"
Label "$(([int]$end.loans).ToString('N0')) loans ($(Change $end.loans_mom_pct) MoM)" 75 724 21
Label "$(Millions $end.funded) funded ($(Change $end.funded_mom_pct) MoM)" 493 724 21
Label "$(Millions $end.repaid) cohort repayments ($(Change $end.repaid_mom_pct) MoM)" 911 724 21
Save 'summary'

Canvas 'OVERVIEW' 'Origination trends' 'Monthly production and the segments with the most funded principal' $note
Panel 52 208 1396 298 'Funded principal by origination month'
$left = 145
$baseline = 445
$span = 1250
$ceiling = 32
foreach ($tick in 0,10,20,30) {
    $y = $baseline - 177*$tick/$ceiling
    Line $left $y ($left+$span) $y '#D5E3EC'
    Label ('$' + $tick + 'M') 86 ($y-11) 15 $muted
}
$prior = $null
for ($i=0; $i -lt $months.Count; $i++) {
    $x = $left + $span*$i/($months.Count-1)
    $y = $baseline - 177 * [decimal]$months[$i].funded / 1000000 / $ceiling
    if ($prior) { Line $prior[0] $prior[1] $x $y $teal 4 }
    $prior = @($x, $y)
    if ($i % 6 -eq 0) {
        Label (([datetime]$months[$i].issue_month).ToString('MMM yy')) ($x-22) 456 15 $muted
    }
}
function Bars($x, $title, $rows) {
    Panel $x 528 687 253 $title
    $maximum = [decimal]$rows[0].Amount
    for ($i=0; $i -lt $rows.Count; $i++) {
        $y = 584 + 33*$i
        $width = 315 * [decimal]$rows[$i].Amount / $maximum
        Label $rows[$i].Name ($x+21) ($y-2) 17
        Box ($x+213) $y $width 19 $teal
        Label (Millions $rows[$i].Amount) ($x+224+$width) ($y-2) 16 $muted
    }
}
$p = @($purposes | Select-Object -First 5 | ForEach-Object {
    [pscustomobject]@{ Name=$_.purpose.Replace('_',' '); Amount=[decimal]$_.funded }
})
$s = @($loans | Group-Object state | ForEach-Object {
    [pscustomobject]@{ Name=$_.Name; Amount=($_.Group | Measure-Object funded -Sum).Sum }
} | Sort-Object Amount -Descending | Select-Object -First 5)
Bars 52 'Top five purposes by funded principal' $p
Bars 761 'Top five states by funded principal' $s
Save 'overview'

Canvas 'DETAILS' 'Loan-level records' "$latest origination cohort  |  12 loans sorted by descending loan ID" 'Source: LendingClub public archive  |  The Excel Loans sheet contains all 39,717 records with filters.'
Panel 52 209 1396 571 'Latest cohort preview'
$headers = @('Loan ID', 'State', 'Purpose', 'Grade', 'Term', 'Funded', 'Repaid', 'Interest', 'DTI', 'Outcome')
$cols = @(84,208,284,534,616,725,858,1001,1135,1273)
Box 74 260 1352 36 $navy
for ($i=0; $i -lt $cols.Count; $i++) { Label $headers[$i] $cols[$i] 266 17 '#FFFFFF' -Bold }
$recent = $loans | Where-Object issue_month -EQ $end.issue_month |
    Sort-Object { [long]$_.loan_id } -Descending | Select-Object -First 12
$y = 301
foreach ($loan in $recent) {
    $outcome = switch ($loan.loan_status) { 'Fully Paid' {'Good'} 'Charged Off' {'Bad'} default {'Open'} }
    Box 74 $y 1352 37 $paper
    $fields = @($loan.loan_id, $loan.state, $loan.purpose.Replace('_',' '), $loan.grade,
                "$($loan.term_months) mo", (Money $loan.funded),
                ('$' + ([decimal]$loan.repaid).ToString('N2')), (Rate $loan.interest_pct), (Rate $loan.dti_pct))
    for ($i=0; $i -lt $fields.Count; $i++) { Label $fields[$i] $cols[$i] ($y+7) 17 }
    Label $outcome $cols[-1] ($y+7) 17 $palette[$outcome] -Bold
    $y += 39
}
Save 'details'
foreach ($resource in @($brushes.Values) + @($fonts.Values)) { $resource.Dispose() }
