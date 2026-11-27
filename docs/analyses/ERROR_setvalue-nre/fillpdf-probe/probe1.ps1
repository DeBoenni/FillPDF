# Probe 1: run inside a session that already shows the SetValue NRE.
# Identifies the first failing field and whether the poisoned state is process-global.
$ErrorActionPreference = 'Stop'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

$template = (Resolve-Path .\test\pdf-templates\test_Notenzeugnis.pdf).Path
$fieldToColumn = Get-Content .\test\test-mapping\mapping_Notenzeugnis.json -Raw | ConvertFrom-Json -AsHashtable
$rows = @(Read-ExcelData -Path .\test\test-data\test_Notenzeugnis.xlsx)
$row = $rows[0]
$values = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn
$out = Join-Path $env:TEMP ('fillpdf-probe-out-' + [guid]::NewGuid().ToString('N') + '.pdf')

Write-Output "=== probe: Notenzeugnis row 1, direct SetValue loop ==="
$doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($template), [iText.Kernel.Pdf.PdfWriter]::new($out))
$form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
foreach ($key in @($values.Keys)) {
    $field = $form.GetField([string]$key)
    Write-Output ("FIELD: " + $key + " | type=" + $field.GetFormType() + " | len=" + ([string]$values[$key]).Length)
    try {
        [void]$field.SetValue([string]$values[$key])
        Write-Output "  OK"
    }
    catch {
        Write-Output ("  FAIL-TYPE: " + $_.Exception.InnerException.GetType().FullName)
        Write-Output ("  FAIL-MSG: " + $_.Exception.InnerException.Message)
        break
    }
}
try { $doc.Close() } catch { Write-Output ("doc.Close failed: " + $_.Exception.Message) }

Write-Output "=== probe 2: small template test.pdf in same session ==="
$t2 = (Resolve-Path .\test\pdf-templates\test.pdf).Path
$m2 = Get-Content .\test\test-mapping\mapping.json -Raw | ConvertFrom-Json -AsHashtable
$r2 = @(Import-SemicolonCsv -Path .\test\test-data\data.csv -EncodingName utf-8)[0]
$v2 = ConvertTo-FieldMap -Row $r2 -FieldToColumn $m2
$o2 = Join-Path $env:TEMP ('fillpdf-probe-out2-' + [guid]::NewGuid().ToString('N') + '.pdf')
$doc2 = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($t2), [iText.Kernel.Pdf.PdfWriter]::new($o2))
$form2 = [iText.Forms.PdfAcroForm]::GetAcroForm($doc2, $false)
foreach ($key in @($v2.Keys)) {
    $field2 = $form2.GetField([string]$key)
    Write-Output ("FIELD2: " + $key)
    try {
        [void]$field2.SetValue([string]$v2[$key])
        Write-Output "  OK"
    }
    catch {
        Write-Output ("  FAIL-TYPE: " + $_.Exception.InnerException.GetType().FullName)
        break
    }
}
try { $doc2.Close() } catch { Write-Output ("doc2.Close failed: " + $_.Exception.Message) }
Write-Output "=== probe done ==="
