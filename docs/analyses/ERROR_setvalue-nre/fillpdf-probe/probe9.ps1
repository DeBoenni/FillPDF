# Probe 9: flip hunt - run the fill pipeline row by row; after every row check the
# layout engine with a plain paragraph draw; on first failure dump FontCache with keys.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

$template = (Resolve-Path .\test\pdf-templates\test_Notenzeugnis.pdf).Path
$fieldToColumn = Get-Content .\test\test-mapping\mapping_Notenzeugnis.json -Raw | ConvertFrom-Json -AsHashtable
$rows = @(Read-ExcelData -Path .\test\test-data\test_Notenzeugnis.xlsx)

function Test-PlainLayout {
    try {
        $out = Join-Path $env:TEMP ('fillpdf-flipcheck-' + [guid]::NewGuid().ToString('N') + '.pdf')
        $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
        $page = $d.AddNewPage()
        $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
        $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
        [void]$cv.Add([iText.Layout.Element.Paragraph]::new('flip check'))
        $d.Close()
        return $true
    } catch { return $false }
}

Write-Output "start: baseline plain layout"
Write-Output ("baseline plain layout: " + $(if (Test-PlainLayout) { 'OK' } else { 'ALREADY BROKEN' }))

$flipped = $false
for ($r = 0; $r -lt $rows.Count -and -not $flipped; $r++) {
    $values = ConvertTo-FieldMap -Row $rows[$r] -FieldToColumn $fieldToColumn
    $out = Join-Path $env:TEMP ('fillpdf-flip-' + $r + '-' + [guid]::NewGuid().ToString('N') + '.pdf')
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($template), [iText.Kernel.Pdf.PdfWriter]::new($out))
    $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
    $fieldFailed = ''
    foreach ($key in @($values.Keys)) {
        $field = $form.GetField([string]$key)
        try {
            [void]$field.SetValue([string]$values[$key])
        } catch {
            $fieldFailed = [string]$key
            break
        }
    }
    try { $doc.Close() } catch { }
    $ok = Test-PlainLayout
    Write-Output ("row " + ($r + 1) + ": fill=" + $(if ($fieldFailed) { ('FAILED at field ' + $fieldFailed) } else { 'ok' }) + " | plain=" + $(if ($ok) { 'OK' } else { 'FLIPPED' }))
    if (-not $ok -or $fieldFailed) { $flipped = $true }
}

Write-Output "### FontCache at flip/end (with key details):"
$dict = [iText.IO.Font.FontCache].GetField('fontCache', [System.Reflection.BindingFlags]'Static,NonPublic').GetValue($null)
foreach ($key in @($dict.Keys)) {
    $val = $dict[$key]
    $kf = @()
    foreach ($f in $key.GetType().GetFields([System.Reflection.BindingFlags]'Instance,NonPublic,Public')) {
        try { $kf += ($f.Name + '=' + $f.GetValue($key)) } catch { $kf += ($f.Name + '=?') }
    }
    $fn = ''
    try { $fn = $val.GetType().GetField('fontNames', [System.Reflection.BindingFlags]'Instance,NonPublic').GetValue($val).ToString() } catch { }
    $cs = ''
    try { $cs = [string]$val.GetType().GetField('characterSet', [System.Reflection.BindingFlags]'Instance,NonPublic').GetValue($val) } catch { }
    Write-Output ("  key[" + ($kf -join ';') + "] -> " + $(if ($null -eq $val) { '<null>' } else { ($val.GetType().Name + ' ' + $fn + ' charset=' + $cs) }))
}
Write-Output "### probe9 done"
