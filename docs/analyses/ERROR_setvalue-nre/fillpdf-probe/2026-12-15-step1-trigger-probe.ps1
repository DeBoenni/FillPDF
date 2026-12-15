#Requires -Version 7.6
<#
.SYNOPSIS
    Experiment 2026-12-15, step 1: deterministic trigger probes on pwsh 7.7.1 / .NET 11.0.1.

.DESCRIPTION
    Part of docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md.
    In ONE fresh pwsh process: baseline flip check (plain Paragraph on a Canvas), then
    $Iterations times { one small in-process FillPdf run (CSV workload) + flip check }.
    Run this script three times in fresh processes, once per environment configuration:
    default, DOTNET_TieredCompilation=0, DOTNET_TieredPGO=0. On .NET 11.0.0 the
    TieredCompilation=0 run failed on the FIRST layout call — the sharpest yes/no.
    All outputs go to $env:TEMP\fillpdf-771-experiment\; nothing is written to out/.
#>
param(
    [int]$Iterations = 20,
    [string]$Label = 'default'
)

$ErrorActionPreference = 'Continue'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..\..')).Path
$expRoot  = Join-Path $env:TEMP 'fillpdf-771-experiment'
$logDir   = Join-Path $expRoot 'logs'
[void][System.IO.Directory]::CreateDirectory($logDir)
$script:LogFile = Join-Path $logDir ("2026-12-15-step1-" + $Label + '.log')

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
    return ('PSVersion={0} Framework={1} coreclr={2} TieredCompilation={3} TieredPGO={4}' -f `
        $PSVersionTable.PSVersion.ToString(), `
        [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription, `
        $coreclrVersion, `
        [Environment]::GetEnvironmentVariable('DOTNET_TieredCompilation'), `
        [Environment]::GetEnvironmentVariable('DOTNET_TieredPGO'))
}

# Load iText once so the flip check can run before the first fill (Import-iText is idempotent).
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

function Invoke-SmallFill {
    param([string]$OutDir)
    $out = & (Join-Path $repoRoot 'FillPdf.ps1') `
        -Template (Join-Path $repoRoot 'test\pdf-templates\test.pdf') `
        -Data (Join-Path $repoRoot 'test\test-data\data.csv') `
        -Mapping (Join-Path $repoRoot 'test\test-mapping\mapping.json') `
        -OutputDir $OutDir -NoFlatten 2>&1 | ForEach-Object { [string]$_ }
    # FillPdf.ps1 only calls exit on failure; on success $LASTEXITCODE keeps its previous
    # value (empty on a fresh process) — normalize to 0.
    $rc = if ($null -eq $LASTEXITCODE -or "$LASTEXITCODE" -eq '') { 0 } else { [int]$LASTEXITCODE }
    $nre = @($out | Where-Object { $_ -match 'NullReferenceException|Object reference not set' }).Count
    return [pscustomobject]@{ Rc = $rc; NreLines = $nre; Output = $out }
}

Write-Log ("STEP1 label=" + $Label + " iterations=" + $Iterations)
Write-Log ("ENV " + (Get-EnvLine))

$base = Test-PlainLayout
Write-Log ("baseline flip-check=" + $(if ($null -eq $base) { 'HEALTHY' } else { 'FAIL ' + $base }))

$firstFlip = 0
for ($i = 1; $i -le $Iterations; $i++) {
    $outDir = Join-Path $expRoot ('step1\' + $Label + '\fill-' + $i)
    $fill = Invoke-SmallFill -OutDir $outDir
    $flip = Test-PlainLayout
    $flipState = if ($null -eq $flip) { 'HEALTHY' } else { 'FAIL ' + $flip }
    if ($null -ne $flip -and $firstFlip -eq 0) { $firstFlip = $i }
    Write-Log ("iter " + $i.ToString('00') + " fill_rc=" + $fill.Rc + " fill_nre_lines=" + $fill.NreLines + " flip=" + $flipState)
    if ($fill.Rc -ne 0) {
        Write-Log ("  fill output tail: " + (($fill.Output | Select-Object -Last 3) -join ' | '))
    }
}

if ($firstFlip -gt 0) {
    Write-Log ("RESULT: FLIPPED at iteration $firstFlip of $Iterations")
} else {
    Write-Log ("RESULT: no flip in $Iterations iterations (label=$Label)")
}
