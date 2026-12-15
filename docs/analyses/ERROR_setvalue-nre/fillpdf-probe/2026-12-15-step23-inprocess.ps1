#Requires -Version 7.6
<#
.SYNOPSIS
    Experiment 2026-12-15, steps 2+3: repeated in-process runs in ONE pwsh 7.7.1 process.

.DESCRIPTION
    Part of docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md.
    Step 2: 10 consecutive in-process invocations (& ./FillPdf.ps1) of the CSV workload
    (test.pdf + data.csv + mapping.json, -NoFlatten), each to its own temp output dir;
    after each run the field values of the output PDF are read back and compared with the
    CSV row, and the layout flip check runs. Then 3 runs of the heavy XLSX workload
    (test_Notenzeugnis.pdf + test_Notenzeugnis.xlsx, 25 rows) with output-count check + flip
    check. Step 3: Import-Module Pester -RequiredVersion 5.7.1, then 3x consecutive
    Invoke-Pester -Path ./test in the SAME process (deliberately violating the fresh-process
    convention — this is the runtime test; the 3rd run failed under pwsh 7.7.0).
    Run this script 3 times in 3 fresh pwsh processes (step 4). All outputs go to
    $env:TEMP\fillpdf-771-experiment\; nothing is written to out/; no repo source file is
    modified.
#>
param(
    [string]$Label = 'proc1',
    [int]$CsvRuns = 10,
    [int]$XlsxRuns = 3,
    [int]$PesterPasses = 3
)

$ErrorActionPreference = 'Continue'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..\..')).Path
$expRoot  = Join-Path $env:TEMP 'fillpdf-771-experiment'
$logDir   = Join-Path $expRoot 'logs'
[void][System.IO.Directory]::CreateDirectory($logDir)
$script:LogFile = Join-Path $logDir ("2026-12-15-step23-" + $Label + '.log')

function Write-Log {
    param([string]$Line)
    $stamp = (Get-Date).ToString('HH:mm:ss.fff')
    $full = "[$stamp] $Line"
    Write-Output $full
    Add-Content -LiteralPath $script:LogFile -Value $full -Encoding utf8
}

function Get-EnvLine {
    $rtDir = [System.Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()
    $coreclr = Join-Path $rtDir 'coreclr.dll'
    $coreclrVersion = if (Test-Path -LiteralPath $coreclr) { (Get-Item -LiteralPath $coreclr).VersionInfo.FileVersion } else { 'n/a' }
    return ('PSVersion={0} Framework={1} coreclr={2} PID={3}' -f `
        $PSVersionTable.PSVersion.ToString(), `
        [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription, `
        $coreclrVersion, `
        $PID)
}

Get-ChildItem -Path (Join-Path $repoRoot 'functions' '*.ps1') -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

function Test-PlainLayout {
    # Returns $null when healthy, otherwise the exception type + message.
    try {
        $out = Join-Path $expRoot ('flipcheck-' + $Label + '-' + [guid]::NewGuid().ToString('N') + '.pdf')
        $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
        $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($d.AddNewPage())
        $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
        [void]$cv.Add([iText.Layout.Element.Paragraph]::new('flip check'))
        $d.Close()
        return $null
    } catch {
        $inner = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception }
        return ($inner.GetType().FullName + ': ' + $inner.Message)
    }
}

function Get-PdfFieldValue {
    param([string]$Path, [string]$Field)
    $document = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($Path))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($document, $false)
        if ($null -eq $form) { return $null }
        $formField = $form.GetField($Field)
        if ($null -eq $formField) { return $null }
        return $formField.GetValueAsString()
    } finally {
        $document.Close()
    }
}

function Invoke-Fill {
    param([string]$Template, [string]$Data, [string]$Mapping, [string]$OutDir)
    $out = & (Join-Path $repoRoot 'FillPdf.ps1') -Template $Template -Data $Data -Mapping $Mapping -OutputDir $OutDir -NoFlatten 2>&1 |
        ForEach-Object { [string]$_ }
    # FillPdf.ps1 only calls exit on failure; on success $LASTEXITCODE keeps its previous
    # value (empty on a fresh process) — normalize to 0.
    $rc = if ($null -eq $LASTEXITCODE -or "$LASTEXITCODE" -eq '') { 0 } else { [int]$LASTEXITCODE }
    $nre = @($out | Where-Object { $_ -match 'NullReferenceException|Object reference not set' })
    return [pscustomobject]@{ Rc = $rc; NreLines = $nre; Output = $out }
}

function Test-Flip {
    $flip = Test-PlainLayout
    if ($null -eq $flip) { return 'HEALTHY' }
    return 'FAIL ' + $flip
}

# -------------------------------------------------------------------------------------------------------------------- #
# Expected field values from the CSV row + mapping (shorthand: field -> column).

$csvPath    = Join-Path $repoRoot 'test\test-data\data.csv'
$mappingPath = Join-Path $repoRoot 'test\test-mapping\mapping.json'
$rows = @(Import-SemicolonCsv -Path $csvPath -EncodingName 'utf-8')
$mappingObj = Get-Content -LiteralPath $mappingPath -Raw | ConvertFrom-Json
$expected = [ordered]@{}
foreach ($field in @($mappingObj.PSObject.Properties.Name)) {
    $expected[$field] = [string]$rows[0].($mappingObj.$field)
}

Write-Log ("STEP23 label=" + $Label + " csvRuns=" + $CsvRuns + " xlsxRuns=" + $XlsxRuns + " pesterPasses=" + $PesterPasses)
Write-Log ("ENV " + (Get-EnvLine))

# -------------------------------------------------------------------------------------------------------------------- #
# Step 2a: CSV workload, in-process, read-back verified.

$csvOk = 0
$csvFlipFail = 0
for ($i = 1; $i -le $CsvRuns; $i++) {
    $outDir = Join-Path $expRoot ('step2\' + $Label + '\csv-run-' + $i)
    $fill = Invoke-Fill -Template (Join-Path $repoRoot 'test\pdf-templates\test.pdf') -Data $csvPath -Mapping $mappingPath -OutDir $outDir
    $readback = 'n/a'
    if ($fill.Rc -eq 0) {
        $pdf = Join-Path $outDir 'test_filled_1.pdf'
        if (Test-Path -LiteralPath $pdf) {
            $mismatches = @()
            foreach ($field in $expected.Keys) {
                $actual = Get-PdfFieldValue -Path $pdf -Field $field
                if ($actual -ne $expected[$field]) { $mismatches += ("{0}: expected '{1}' got '{2}'" -f $field, $expected[$field], $actual) }
            }
            $readback = if ($mismatches.Count -eq 0) { 'OK' } else { 'MISMATCH ' + ($mismatches -join '; ') }
        } else {
            $readback = 'MISSING test_filled_1.pdf'
        }
    }
    $flip = Test-Flip
    if ($flip -ne 'HEALTHY') { $csvFlipFail++ }
    if ($fill.Rc -eq 0 -and $readback -eq 'OK' -and $flip -eq 'HEALTHY') { $csvOk++ }
    Write-Log ("csv-run " + $i.ToString('00') + " rc=" + $fill.Rc + " nre_lines=" + $fill.NreLines.Count + " readback=" + $readback + " flip=" + $flip)
    if ($fill.Rc -ne 0) { Write-Log ("  fill output tail: " + (($fill.Output | Select-Object -Last 3) -join ' | ')) }
}

# -------------------------------------------------------------------------------------------------------------------- #
# Step 2b: heavy XLSX workload (25 rows), in-process.

$xlsxPath = Join-Path $repoRoot 'test\test-data\test_Notenzeugnis.xlsx'
$xlsxRowCount = @(Read-ExcelData -Path $xlsxPath).Count
Write-Log ("xlsx fixture rows=" + $xlsxRowCount)
$xlsxOk = 0
$xlsxFlipFail = 0
for ($i = 1; $i -le $XlsxRuns; $i++) {
    $outDir = Join-Path $expRoot ('step2\' + $Label + '\xlsx-run-' + $i)
    $fill = Invoke-Fill -Template (Join-Path $repoRoot 'test\pdf-templates\test_Notenzeugnis.pdf') `
        -Data $xlsxPath `
        -Mapping (Join-Path $repoRoot 'test\test-mapping\mapping_Notenzeugnis.json') -OutDir $outDir
    $pdfCount = @(Get-ChildItem -LiteralPath $outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue).Count
    $flip = Test-Flip
    if ($flip -ne 'HEALTHY') { $xlsxFlipFail++ }
    if ($fill.Rc -eq 0 -and $pdfCount -eq $xlsxRowCount -and $flip -eq 'HEALTHY') { $xlsxOk++ }
    Write-Log ("xlsx-run " + $i + " rc=" + $fill.Rc + " nre_lines=" + $fill.NreLines.Count + " pdfs=" + $pdfCount + " flip=" + $flip)
    if ($fill.Rc -ne 0) { Write-Log ("  fill output tail: " + (($fill.Output | Select-Object -Last 3) -join ' | ')) }
}

# -------------------------------------------------------------------------------------------------------------------- #
# Step 2c: heavier XLSX workload — the repo fixture has only 1 data row, so build a 25-row
# copy in $env:TEMP (never in the repo) and run it 3x in-process, matching the plan's
# "25 rows" intent.

$heavyOk = 0
try {
    Import-Module -Name ImportExcel
    $srcRows = @(Read-ExcelData -Path $xlsxPath)
    $heavyRows = for ($n = 1; $n -le 25; $n++) { $srcRows[0] }
    $heavyXlsx = Join-Path $expRoot ('step2\' + $Label + '\heavy25.xlsx')
    [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $heavyXlsx))
    # No -NoHeader: headers must come from the row property names, otherwise the first
    # data row would be imported back as duplicate column headers.
    Export-Excel -Path $heavyXlsx -InputObject $heavyRows -WorksheetName 'Sheet1'
    Write-Log ("heavy xlsx built rows=25 path=" + $heavyXlsx)
    for ($i = 1; $i -le $XlsxRuns; $i++) {
        $outDir = Join-Path $expRoot ('step2\' + $Label + '\heavy-run-' + $i)
        $fill = Invoke-Fill -Template (Join-Path $repoRoot 'test\pdf-templates\test_Notenzeugnis.pdf') `
            -Data $heavyXlsx `
            -Mapping (Join-Path $repoRoot 'test\test-mapping\mapping_Notenzeugnis.json') -OutDir $outDir
        $pdfCount = @(Get-ChildItem -LiteralPath $outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue).Count
        $flip = Test-Flip
        if ($flip -ne 'HEALTHY') { $xlsxFlipFail++ }
        if ($fill.Rc -eq 0 -and $pdfCount -eq 25 -and $flip -eq 'HEALTHY') { $heavyOk++ }
        Write-Log ("heavy-run " + $i + " rc=" + $fill.Rc + " nre_lines=" + $fill.NreLines.Count + " pdfs=" + $pdfCount + " flip=" + $flip)
        if ($fill.Rc -ne 0) { Write-Log ("  fill output tail: " + (($fill.Output | Select-Object -Last 3) -join ' | ')) }
    }
} catch {
    Write-Log ("heavy xlsx setup/run THREW " + $_.Exception.GetType().FullName + ': ' + $_.Exception.Message)
}

# -------------------------------------------------------------------------------------------------------------------- #
# Step 3: 3x consecutive Invoke-Pester in this same process.

Import-Module Pester -RequiredVersion 5.7.1
$pesterOk = 0
# NB: loop variable must not be named $p — Pester's Invoke-Pester overwrites $P in the
# caller scope (PowerShell is case-insensitive), which aborted the loop after pass 1 in the
# first run of this probe.
for ($passIdx = 1; $passIdx -le $PesterPasses; $passIdx++) {
    try {
        $r = Invoke-Pester -Path (Join-Path $repoRoot 'test') -PassThru -Output None
        Write-Log ("pester-pass " + $passIdx + " passed=" + $r.PassedCount + " failed=" + $r.FailedCount + " skipped=" + $r.SkippedCount + " total=" + $r.TotalCount)
        if ($r.FailedCount -eq 0) { $pesterOk++ }
        if ($r.FailedCount -gt 0) {
            $failedNames = @($r.Failed | Select-Object -First 5 | ForEach-Object { $_.Name })
            Write-Log ("  failed tests: " + ($failedNames -join '; '))
        }
    } catch {
        Write-Log ("pester-pass " + $passIdx + " THREW " + $_.Exception.GetType().FullName + ': ' + $_.Exception.Message)
    }
    $flip = Test-Flip
    Write-Log ("pester-pass " + $passIdx + " flip-after=" + $flip)
    if ($flip -ne 'HEALTHY') { $csvFlipFail++ }
}

# -------------------------------------------------------------------------------------------------------------------- #

$verdict = if (($csvOk -eq $CsvRuns) -and ($xlsxOk -eq $XlsxRuns) -and ($heavyOk -eq $XlsxRuns) -and ($pesterOk -eq $PesterPasses) -and ($csvFlipFail -eq 0)) { 'GREEN' } else { 'RED' }
Write-Log ("SUMMARY label=" + $Label + " csvOk=$csvOk/$CsvRuns xlsxOk=$xlsxOk/$XlsxRuns heavyOk=$heavyOk/$XlsxRuns pesterOk=$pesterOk/$PesterPasses flipFails=$csvFlipFail VERDICT=$verdict")
