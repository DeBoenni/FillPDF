# Choice-appearance probe: dump the Halbjahr combobox appearance of the evidence files,
# regenerate the row-25 fill (un-flattened) and run the value/field matrix.
# Report and generated PDFs go to $env:TEMP\fillpdf-choice-appearance-shift\ - never to out\.
param(
    [string]$ReportPath
)
$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Get-ChildItem (Join-Path $repo 'functions\*.ps1') -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

if (-not $ReportPath) { $ReportPath = Join-Path $env:TEMP 'fillpdf-choice-appearance-shift\choice-appearance-shift-report.txt' }
$workDir = Split-Path $ReportPath -Parent
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

$report = [System.Text.StringBuilder]::new()
function Add-Report([string]$s = '') { [void]$report.AppendLine($s); Write-Output $s }

function Get-StreamText($obj) {
    if ($obj -is [iText.Kernel.Pdf.PdfStream]) {
        return [System.Text.Encoding]::GetEncoding('ISO-8859-1').GetString($obj.GetBytes($true))
    }
    return $null
}

# Decoded /AP /N stream(s) of every widget of a field; empty list if the form is gone.
function Get-FieldAppearances([string]$path, [string]$fieldName) {
    $result = @()
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($path))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        if ($null -eq $form) { return $result }
        $field = $form.GetField($fieldName)
        if ($null -eq $field) { return $result }
        foreach ($w in $field.GetWidgets()) {
            $rect = $w.GetRectangle().ToRectangle()
            $result += ("widget rect: {0} x {1}" -f [math]::Round($rect.GetWidth(), 3), [math]::Round($rect.GetHeight(), 3))
            foreach ($k in $w.GetPdfObject().KeySet()) {
                if ("$k".TrimStart('/') -ne 'AP') { continue }
                $ap = $w.GetPdfObject().Get($k, $true)
                foreach ($state in $ap.KeySet()) {
                    $stream = $ap.Get($state, $true)
                    if ($stream -is [iText.Kernel.Pdf.PdfStream]) {
                        $result += ("AP/{0} stream:" -f "$state")
                        $result += (Get-StreamText $stream)
                    }
                }
            }
        }
        return $result
    }
    finally { $doc.Close() }
}

$template = Join-Path $repo 'test\pdf-templates\test_Notenzeugnis.pdf'
$filled25 = Join-Path $repo 'out\test_Notenzeugnis_filled_25.pdf'
$manuell  = Join-Path $repo 'out\test_Notenzeugnis_manuellAusgefüllt.pdf'

Add-Report ('=' * 90)
Add-Report '1) Halbjahr field of the three evidence files'
Add-Report ('=' * 90)

# Template: structure dump (type, flags, options, value, DA)
$doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($template))
try {
    $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
    $field = $form.GetField('Halbjahr')
    $dict = $field.GetPdfObject()
    foreach ($k in $dict.KeySet()) {
        if (@('FT', 'Ff', 'V', 'DA', 'Rect') -notcontains "$k".TrimStart('/')) { continue }
        $obj = $dict.Get($k, $true)
        if ("$k".TrimStart('/') -eq 'Ff') {
            $ff = [int]$obj.IntValue()
            $names = @{ 1 = 'Combo'; 2 = 'Edit'; 3 = 'Sort'; 19 = 'Multiselect'; 20 = 'DoNotSpellCheck'; 22 = 'CommitOnSelChange' }
            $bits = @()
            for ($b = 0; $b -lt 24; $b++) {
                if ($ff -band (1 -shl $b)) {
                    $pos = $b + 1
                    $label = if ($names.ContainsKey($pos)) { $names[$pos] } else { 'reserved' }
                    $bits += ("{0} ({1})" -f $pos, $label)
                }
            }
            Add-Report ("  template /Ff = {0} (0x{1}) -> ISO bits: {2}" -f $ff, $ff.ToString('X'), ($bits -join ', '))
        }
        else {
            Add-Report ("  template {0}: {1}" -f $k, $obj)
        }
    }
    foreach ($k in $dict.KeySet()) {
        if ("$k".TrimStart('/') -ne 'Opt') { continue }
        $i = 0
        foreach ($o in $dict.Get($k, $true).ToList()) {
            Add-Report ("  template /Opt[{0}] = '{1}'" -f $i, "$o")
            $i++
        }
    }
}
finally { $doc.Close() }

# /Ff and rect of every /Ch field in both templates: none carries the Combo bit,
# including the correctly placed one in test.pdf -> the flags are not the discriminator.
Add-Report '--- /Ch overview (both templates): rect and /Ff'
foreach ($tpl2 in @($template, (Join-Path $repo 'test\pdf-templates\test.pdf'))) {
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($tpl2))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        $fields = $form.GetAllFormFields()
        foreach ($key in @($fields.Keys | Sort-Object)) {
            $f = $fields[$key]
            if ("$($f.GetFormType())" -ne '/Ch') { continue }
            $dict = $f.GetPdfObject()
            $ff = 0
            foreach ($k in $dict.KeySet()) {
                if ("$k".TrimStart('/') -eq 'Ff') { $ff = [int]$dict.Get($k, $true).IntValue() }
            }
            $rect = @($f.GetWidgets())[0].GetRectangle().ToRectangle()
            Add-Report ("    {0} | {1} | rect {2} x {3} | Ff={4} (0x{5})" -f `
                [System.IO.Path]::GetFileName($tpl2), $key,
                [math]::Round($rect.GetWidth(), 3), [math]::Round($rect.GetHeight(), 3),
                $ff, $ff.ToString('X'))
        }
    }
    finally { $doc.Close() }
}

foreach ($evidence in @(
        @{ Label = 'template';  Path = $template },
        @{ Label = 'filled_25'; Path = $filled25 },
        @{ Label = 'manuell';   Path = $manuell }
    )) {
    Add-Report ("--- {0}: {1}" -f $evidence.Label, $evidence.Path)
    if (-not (Test-Path -LiteralPath $evidence.Path)) {
        Add-Report '    skipped (file not found)'
        continue
    }
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($evidence.Path))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        if ($null -eq $form) { Add-Report '    no AcroForm (flattened) - see content stream, /Fm6 in the page XObjects'; continue }
        Add-Report ("    Halbjahr value: '{0}'" -f $form.GetField('Halbjahr').GetValueAsString())
    }
    finally { $doc.Close() }
    foreach ($line in (Get-FieldAppearances $evidence.Path 'Halbjahr')) {
        foreach ($l in ($line -split "`n")) { Add-Report ("    " + $l.TrimEnd("`r")) }
    }
}

# filled_25 is flattened: dump the page form XObject that matches the widget size.
if (Test-Path -LiteralPath $filled25) {
    Add-Report ("--- filled_25: page form XObjects with BBox 0 0 14.24 14.17 (the Halbjahr appearance)")
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($filled25))
    try {
        $page = $doc.GetPage(1)
        foreach ($k in $page.GetPdfObject().KeySet()) {
            if ("$k".TrimStart('/') -ne 'Resources') { continue }
            $res = $page.GetPdfObject().Get($k, $true)
            foreach ($k2 in $res.KeySet()) {
                if ("$k2".TrimStart('/') -ne 'XObject') { continue }
                $xo = $res.Get($k2, $true)
                foreach ($name in $xo.KeySet()) {
                    $o = $xo.Get($name, $true)
                    if ($o -isnot [iText.Kernel.Pdf.PdfStream]) { continue }
                    foreach ($e in $o.KeySet()) {
                        if ("$e".TrimStart('/') -eq 'BBox' -and "$($o.Get($e, $true))" -match '^0 0 14\.2') {
                            Add-Report ("    {0} ({1}):" -f $name, $o.Get($e, $true))
                            foreach ($l in ((Get-StreamText $o) -split "`n")) { Add-Report ("      " + $l.TrimEnd("`r")) }
                        }
                    }
                }
            }
        }
    }
    finally { $doc.Close() }
}

Add-Report ''
Add-Report ('=' * 90)
Add-Report '2) Regenerated row-25 fill, un-flattened (same code path as FillPdf.ps1)'
Add-Report ('=' * 90)

$rows = @(Read-ExcelData -Path (Join-Path $repo 'test\test-data\test_Notenzeugnis.xlsx'))
$fieldToColumn = Get-Content -LiteralPath (Join-Path $repo 'test\test-mapping\mapping_Notenzeugnis.json') -Raw | ConvertFrom-Json -AsHashtable
$fieldValues = ConvertTo-FieldMap -Row $rows[24] -FieldToColumn $fieldToColumn
Add-Report ("row-25 mapped values (Halbjahr, Klasse, Datum, geboren am): '{0}' '{1}' '{2}' '{3}'" -f `
    $fieldValues['Halbjahr'], $fieldValues['Klasse'], $fieldValues['Datum'], $fieldValues['geboren am'])
$reproPath = Join-Path $workDir 'repro_row25_noflatten.pdf'
Set-PdfFormFields -Path $template -Data $fieldValues -OutputPath $reproPath -FlattenFields:$false
foreach ($line in (Get-FieldAppearances $reproPath 'Halbjahr')) {
    foreach ($l in ($line -split "`n")) { Add-Report ("    " + $l.TrimEnd("`r")) }
}

Add-Report ''
Add-Report ('=' * 90)
Add-Report '3) Value/field matrix: Tf/Td/Tj operators per generated appearance'
Add-Report ('=' * 90)

function Add-MatrixEntry([string]$fieldName, [string]$value) {
    $outPath = Join-Path $workDir ('matrix_{0}_{1}.pdf' -f ($fieldName -replace '[^A-Za-z0-9]', ''), [Math]::Abs($value.GetHashCode()))
    Set-PdfFormFields -Path $template -Data @{ $fieldName = $value } -OutputPath $outPath -FlattenFields:$false
    Add-Report ("{0} = '{1}':" -f $fieldName, $value.Replace(' ', '<sp>'))
    foreach ($line in (Get-FieldAppearances $outPath $fieldName)) {
        foreach ($l in ($line -split "`n")) {
            $t = $l.Trim()
            if ($t -match 'Tf$|Td$|Tj$|TJ$') { Add-Report ("    " + $t) }
        }
    }
}

foreach ($v in @('1.', '2.', '1', '2', 'X', '  ')) { Add-MatrixEntry 'Halbjahr' $v }
Add-MatrixEntry 'Bezirk' 'Bezirk A'
Add-MatrixEntry 'Entscheidung' 'ja'
Add-MatrixEntry 'Fremdsprache' 'Englisch'
Add-MatrixEntry 'Klasse' '3a'
Add-MatrixEntry 'Datum' '27.11.2026'

[System.IO.File]::WriteAllText($ReportPath, $report.ToString(), [System.Text.UTF8Encoding]::new($false))
Write-Output ("report written: {0}" -f $ReportPath)
