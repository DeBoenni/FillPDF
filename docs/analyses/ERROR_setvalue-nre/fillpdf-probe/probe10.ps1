# Probe 10: phase-isolate the poisoning operation in a healthy session.
# A: read-only template opens (Get-PdfFieldNames) x 30
# B: fill one row (writer) x 10
# C: full FillPdf.ps1 run x 2
# Plain-layout health check after each phase step.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

$template = (Resolve-Path .\test\pdf-templates\test_Notenzeugnis.pdf).Path
$fieldToColumn = Get-Content .\test\test-mapping\mapping_Notenzeugnis.json -Raw | ConvertFrom-Json -AsHashtable
$rows = @(Read-ExcelData -Path .\test\test-data\test_Notenzeugnis.xlsx)

function Test-PlainLayout {
    try {
        $out = Join-Path $env:Temp ('fillpdf-flipcheck-' + [guid]::NewGuid().ToString('N') + '.pdf')
        $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
        $page = $d.AddNewPage()
        $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
        $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
        [void]$cv.Add([iText.Layout.Element.Paragraph]::new('flip check'))
        $d.Close()
        return $true
    } catch { return $false }
}

Write-Output ("start plain: " + $(if (Test-PlainLayout) { 'OK' } else { 'BROKEN' }))

Write-Output "### phase A: 30 read-only opens"
for ($i = 1; $i -le 30; $i++) {
    [void](Get-PdfFieldNames -Path $template)
    if (($i % 5) -eq 0) {
        Write-Output ("  A${i}: plain=" + $(if (Test-PlainLayout) { 'OK' } else { 'FLIPPED' }))
    }
}

Write-Output "### phase B: 10 row fills"
for ($i = 1; $i -le 10; $i++) {
    $values = ConvertTo-FieldMap -Row $rows[0] -FieldToColumn $fieldToColumn
    $out = Join-Path $env:TEMP ('fillpdf-phB-' + $i + '-' + [guid]::NewGuid().ToString('N') + '.pdf')
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($template), [iText.Kernel.Pdf.PdfWriter]::new($out))
    $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
    foreach ($key in @($values.Keys)) {
        try { [void]$form.GetField([string]$key).SetValue([string]$values[$key]) } catch { Write-Output ("  B$i FAILED at field " + $key); break }
    }
    try { $doc.Close() } catch { }
    Write-Output ("  B${i}: plain=" + $(if (Test-PlainLayout) { 'OK' } else { 'FLIPPED' }))
}

Write-Output "### phase C: two full FillPdf.ps1 runs"
for ($i = 1; $i -le 2; $i++) {
    & .\FillPdf.ps1 -Template $template -Data (Resolve-Path .\test\test-data\test_Notenzeugnis.xlsx).Path -Mapping (Resolve-Path .\test\test-mapping\mapping_Notenzeugnis.json).Path -OutputDir (Resolve-Path .\out).Path -NoFlatten 2>&1 | Select-Object -Last 1 | ForEach-Object { Write-Output ("  C$i script: " + $_) }
    Write-Output ("  C${i}: plain=" + $(if (Test-PlainLayout) { 'OK' } else { 'FLIPPED' }))
}
Write-Output "### probe10 done"
