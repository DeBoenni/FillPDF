# Tiering experiment: run FillPdf repeatedly; check the layout engine after each run.
param(
    [string]$OutDir,
    [int]$Runs = 6
)
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

function Test-PlainLayout {
    try {
        $out = Join-Path $env:Temp ('exp-flip-' + [guid]::NewGuid().ToString('N') + '.pdf')
        $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
        $page = $d.AddNewPage()
        $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
        $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
        [void]$cv.Add([iText.Layout.Element.Paragraph]::new('flip check'))
        $d.Close()
        return $true
    } catch { return $false }
}

Write-Output ("ENV: DOTNET_TieredCompilation=" + [Environment]::GetEnvironmentVariable('DOTNET_TieredCompilation') + " DOTNET_TieredPGO=" + [Environment]::GetEnvironmentVariable('DOTNET_TieredPGO'))
Write-Output ("baseline plain=" + $(if (Test-PlainLayout) { 'OK' } else { 'BROKEN' }))
$flipped = $false
for ($i = 1; $i -le $Runs -and -not $flipped; $i++) {
    & .\FillPdf.ps1 -Template .\test\pdf-templates\test_Notenzeugnis.pdf -Data .\test\test-data\test_Notenzeugnis.xlsx -Mapping .\test\test-mapping\mapping_Notenzeugnis.json -OutputDir $OutDir -NoFlatten *> $null
    $rc = $LASTEXITCODE
    $ok = Test-PlainLayout
    Write-Output ("run " + $i + " rc=" + $rc + " plain=" + $(if ($ok) { 'OK' } else { 'FLIPPED' }))
    if (-not $ok) { $flipped = $true }
}
Write-Output ("RESULT: " + $(if ($flipped) { 'FLIPPED' } else { 'no flip in ' + $Runs + ' runs' }))
