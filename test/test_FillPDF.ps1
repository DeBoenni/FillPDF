#!/usr/bin/env pwsh
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

param(
    [string]$PdfPath,
    [string]$CsvPath,
    [string]$MappingPath,
    [string]$RunDirectory,
    [switch]$KeepOutput
)

$ErrorActionPreference = 'Stop'

# -------------------------------------------------------------------------------------------------------------------- #
# Testharness für FillPdf.ps1: startet den Einstiegspunkt gegen test\pdf-templates\test.pdf,
# test\test-data\data.csv und test\test-mapping\mapping.json in einem untergeordneten
# pwsh-Prozess und prüft das Ergebnis - Exitcode,
# geschriebene PDFs und die zurückgelesenen Feldwerte. Geprüft werden ein geglätteter Lauf
# (Standard) und ein editierbarer Lauf (-NoFlatten, Werte lesbar) sowie drei Fehlerpfade.
# Ausgaben landen in einem frischen Ordner im Temp-Verzeichnis, sofern kein -RunDirectory
# angegeben ist; dieser Ordner wird nur entfernt, wenn alle Prüfungen bestanden wurden.

$repoRoot    = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$fillPdfPath = Join-Path $repoRoot 'FillPdf.ps1'
$pwshExe     = [Environment]::ProcessPath

if (-not $PdfPath)     { $PdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf' }
if (-not $CsvPath)     { $CsvPath = Join-Path $PSScriptRoot 'test-data' 'data.csv' }
if (-not $MappingPath) { $MappingPath = Join-Path $PSScriptRoot 'test-mapping' 'mapping.json' }
$MappingExtendedPath   = Join-Path $PSScriptRoot 'test-mapping' 'template_mapping_extended.json'
$MappingFilenamePath   = Join-Path $PSScriptRoot 'test-mapping' 'mapping_filename.json'
$CsvFilenamePath       = Join-Path $PSScriptRoot 'test-data' 'data_filename.csv'
$TemplateNotenPath     = Join-Path $PSScriptRoot 'pdf-templates' 'test_Notenzeugnis.pdf'
$DataNotenPath         = Join-Path $PSScriptRoot 'test-data' 'test_Notenzeugnis.xlsx'

foreach ($source in @(
        [pscustomobject]@{ Name = 'test PDF'; Path = $PdfPath }
        [pscustomobject]@{ Name = 'test CSV'; Path = $CsvPath }
        [pscustomobject]@{ Name = 'test mapping'; Path = $MappingPath }
        [pscustomobject]@{ Name = 'extended mapping'; Path = $MappingExtendedPath }
        [pscustomobject]@{ Name = '_fileName mapping'; Path = $MappingFilenamePath }
        [pscustomobject]@{ Name = '_fileName CSV'; Path = $CsvFilenamePath }
        [pscustomobject]@{ Name = 'Notenzeugnis PDF'; Path = $TemplateNotenPath }
        [pscustomobject]@{ Name = 'Notenzeugnis XLSX'; Path = $DataNotenPath }
        [pscustomobject]@{ Name = 'main script'; Path = $fillPdfPath }
    )) {
    if (-not (Test-Path -LiteralPath $source.Path -PathType Leaf)) {
        [Console]::Error.WriteLine("Error: $($source.Name) not found: $($source.Path)")
        exit 1
    }
}

$ownsRunDirectory = -not $RunDirectory
if (-not $RunDirectory) {
    $RunDirectory = Join-Path ([System.IO.Path]::GetTempPath()) "fillpdf-main-test-$([guid]::NewGuid().ToString('N'))"
}
if (-not (Test-Path -LiteralPath $RunDirectory)) {
    New-Item -ItemType Directory -Path $RunDirectory -Force | Out-Null
}
$runRoot = (Resolve-Path -LiteralPath $RunDirectory).Path

# Eine Ausgabe-PDF je nicht leerer Zeile nach der Kopfzeile.
$expectedRowCount = @((Get-Content -LiteralPath $CsvPath) | Where-Object { $_ -and $_.Trim() }).Count - 1
$templateHashBefore = (Get-FileHash -LiteralPath $PdfPath -Algorithm SHA256).Hash

$script:failures = 0

function Assert-That {
    param([bool]$Condition, [string]$Description)
    if ($Condition) {
        Write-Host "  [ok]   $Description"
        return
    }
    Write-Host "  [FAIL] $Description"
    $script:failures++
}

# Startet FillPdf.ps1 als untergeordneten Prozess, damit Exitcode und stderr prüfbar sind.
function Invoke-FillPdf {
    param(
        [string]$OutDir,
        [string]$TemplateFile = $PdfPath,
        [string]$CsvFile = $CsvPath,
        [string]$MappingFile = $MappingPath,
        [switch]$NoFlatten
    )
    $arguments = @(
        '-NoProfile', '-File', $fillPdfPath,
        '-Template', $TemplateFile,
        '-Data', $CsvFile,
        '-Mapping', $MappingFile,
        '-OutputDir', $OutDir
    )
    if ($NoFlatten) { $arguments += '-NoFlatten' }

    $text = @(& $pwshExe @arguments 2>&1 | ForEach-Object { [string]$_ })
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = $text }
}

function Show-Result {
    param($Result)
    foreach ($line in $Result.Text) { Write-Host "      $line" }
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
    }
    finally {
        $document.Close()
    }
}

# -------------------------------------------------------------------------------------------------------------------- #

Write-Host "Run directory: '$runRoot'"

# Fall 1: Standardlauf mit Glättung - je Datenzeile entsteht eine PDF, das AcroForm ist danach weg.
Write-Host 'FillPdf.ps1 with default flattening:'
$flattenedDir = Join-Path $runRoot 'flattened'
$flattened = Invoke-FillPdf -OutDir $flattenedDir
Show-Result $flattened

# Exitcode 0, eine PDF je Datenzeile, Name <Vorlage>_filled_<Zeile>.pdf.
Assert-That ($flattened.ExitCode -eq 0) 'exits with 0'
$flattenedFiles = @(Get-ChildItem -LiteralPath $flattenedDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue)
Assert-That ($flattenedFiles.Count -eq $expectedRowCount) "writes $expectedRowCount PDF(s), one per data row"
Assert-That ($flattenedFiles.Name -contains 'test_filled_1.pdf') 'names the output <template>_filled_<row>.pdf'

# Fall 2: Lauf mit -NoFlatten - das AcroForm bleibt erhalten, die Werte sind zurücklesbar.
Write-Host 'FillPdf.ps1 with -NoFlatten (editable AcroForm):'
$editableDir = Join-Path $runRoot 'editable'
$editable = Invoke-FillPdf -OutDir $editableDir -NoFlatten
Show-Result $editable

# Exitcode 0 und die erwartete Ausgabedatei vorhanden.
Assert-That ($editable.ExitCode -eq 0) 'exits with 0'
$editablePdf = Join-Path $editableDir 'test_filled_1.pdf'
Assert-That (Test-Path -LiteralPath $editablePdf -PathType Leaf) "writes 'test_filled_1.pdf'"

# Fall 2b: Erweitertes Mapping (Objekt-Einträge mit concat/value/map, ADR 0007; _fileName mit
# counter aus ADR 0009 benennt die Ausgabedatei) — einmal als Datei, einmal als rohe
# JSON-Zeichenkette übergeben.
Write-Host 'FillPdf.ps1 with extended mapping (file and JSON string):'
$extendedDir = Join-Path $runRoot 'extended'
$extendedFile = Invoke-FillPdf -OutDir $extendedDir -MappingFile $MappingExtendedPath -NoFlatten
Show-Result $extendedFile
Assert-That ($extendedFile.ExitCode -eq 0) 'extended mapping from file exits with 0'
$extendedJsonDir = Join-Path $runRoot 'extended-json'
$extendedJson = Invoke-FillPdf -OutDir $extendedJsonDir -MappingFile (Get-Content -LiteralPath $MappingExtendedPath -Raw) -NoFlatten
Show-Result $extendedJson
Assert-That ($extendedJson.ExitCode -eq 0) 'extended mapping passed as raw JSON string exits with 0'
$extendedPdf = Join-Path $extendedJsonDir 'Donald Duck-001.pdf'
Assert-That (Test-Path -LiteralPath $extendedPdf -PathType Leaf) "writes 'Donald Duck-001.pdf' for the JSON-string mapping (_fileName + counter)"

# Fall 2c: Eigene Ausgabedateinamen über den reservierten Mapping-Schlüssel _fileName —
# concat aus Spalten + Literal + counter mit pad, separator '' (ADR 0009).
Write-Host 'FillPdf.ps1 with custom output file names (_fileName with concat + counter):'
$customDir = Join-Path $runRoot 'custom-names'
$custom = Invoke-FillPdf -OutDir $customDir -CsvFile $CsvFilenamePath -MappingFile $MappingFilenamePath -NoFlatten
Show-Result $custom
Assert-That ($custom.ExitCode -eq 0) 'custom-name mapping exits with 0'
Assert-That (@(Get-ChildItem -LiteralPath $customDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue).Count -eq 2) 'writes 2 PDF(s), one per data row'
Assert-That (Test-Path -LiteralPath (Join-Path $customDir 'Mustermann_Max-001.pdf') -PathType Leaf) "writes 'Mustermann_Max-001.pdf'"
Assert-That (Test-Path -LiteralPath (Join-Path $customDir 'Musterfrau_Erika-002.pdf') -PathType Leaf) "writes 'Musterfrau_Erika-002.pdf'"

# Fall 2d: _fileName als einfache Spalten-Kurzform (String), Name wird abgesichert.
Write-Host 'FillPdf.ps1 with _fileName as a plain column shorthand:'
$shorthandMapping = Join-Path $runRoot 'mapping-filename-shorthand.json'
Set-Content -LiteralPath $shorthandMapping -Value '{ "_fileName": "ComicText", "Textfeld 1": "LangerText" }' -Encoding utf8
$shorthandDir = Join-Path $runRoot 'custom-shorthand'
$shorthand = Invoke-FillPdf -OutDir $shorthandDir -MappingFile $shorthandMapping -NoFlatten
Show-Result $shorthand
Assert-That ($shorthand.ExitCode -eq 0) '_fileName as column shorthand exits with 0'
Assert-That (Test-Path -LiteralPath (Join-Path $shorthandDir 'Donald Duck.pdf') -PathType Leaf) "writes 'Donald Duck.pdf' (column value as name, .pdf appended)"

# Fall 2e: map innerhalb von _fileName (strikte Übersetzung des aufgelösten Werts).
Write-Host 'FillPdf.ps1 with map inside _fileName:'
$mapMapping = Join-Path $runRoot 'mapping-filename-map.json'
Set-Content -LiteralPath $mapMapping -Value '{ "_fileName": { "column": "MarkierungHier", "map": { "Yes": "aktiv", "Off": "inaktiv" } }, "Textfeld 1": "LangerText" }' -Encoding utf8
$mapDir = Join-Path $runRoot 'custom-map'
$mapRun = Invoke-FillPdf -OutDir $mapDir -MappingFile $mapMapping -NoFlatten
Show-Result $mapRun
Assert-That ($mapRun.ExitCode -eq 0) 'map inside _fileName exits with 0'
Assert-That (Test-Path -LiteralPath (Join-Path $mapDir 'aktiv.pdf') -PathType Leaf) "writes 'aktiv.pdf' (map applied to the file name)"

# Fall 2f: dateFormat auf einer XLSX-Datumsspalte in _fileName (Notenzeugnis-Fixtures).
Write-Host 'FillPdf.ps1 with dateFormat on an XLSX date column in _fileName:'
$dateMapping = Join-Path $runRoot 'mapping-filename-date.json'
Set-Content -LiteralPath $dateMapping -Value '{ "_fileName": { "column": "AusgDatum", "dateFormat": "yyyy-MM-dd" } }' -Encoding utf8
$dateDir = Join-Path $runRoot 'custom-date'
$dateRun = Invoke-FillPdf -OutDir $dateDir -TemplateFile $TemplateNotenPath -CsvFile $DataNotenPath -MappingFile $dateMapping -NoFlatten
Show-Result $dateRun
Assert-That ($dateRun.ExitCode -eq 0) 'dateFormat in _fileName on XLSX data exits with 0'
Assert-That (Test-Path -LiteralPath (Join-Path $dateDir '2026-11-27.pdf') -PathType Leaf) "writes '2026-11-27.pdf' (XLSX date formatted with dateFormat)"

# Fehlerpfade - jeder endet mit Exitcode 1 und einer Meldung auf stderr.
Write-Host 'FillPdf.ps1 error paths:'
$errorDir = Join-Path $runRoot 'errors'

# Fehlende Vorlage: Abbruch bei der Pfadprüfung, die Meldung nennt die Datei.
$missingTemplate = Invoke-FillPdf -OutDir $errorDir -TemplateFile (Join-Path $runRoot 'missing.pdf')
Show-Result $missingTemplate
Assert-That ($missingTemplate.ExitCode -eq 1) 'a missing template exits with 1'
Assert-That ((@($missingTemplate.Text) -join "`n") -match 'not found') 'the missing template is named on stderr'

# Mapping auf ein Feld, das die Vorlage nicht kennt: Abbruch vor dem ersten Schreiben.
$badMapping = Join-Path $runRoot 'bad-mapping.json'
Set-Content -LiteralPath $badMapping -Value '{ "NoSuchField": "LangerText" }' -Encoding utf8
$unknownField = Invoke-FillPdf -OutDir $errorDir -MappingFile $badMapping
Show-Result $unknownField
Assert-That ($unknownField.ExitCode -eq 1) 'a mapping naming an unknown PDF field exits with 1'
Assert-That ((@($unknownField.Text) -join "`n") -match 'not present in the PDF') 'the unknown field is named on stderr'

# Fehlendes -Data: Abbruch bei der Eingabevalidierung. Die Meldung muss formatneutral
# sein (CSV und XLSX gleichberechtigt nennen) - Regression gegen die alte Nur-CSV-
# Formulierung "semicolon-delimited CSV file".
$missingDataText = @(& $pwshExe @('-NoProfile', '-File', $fillPdfPath, '-Template', $PdfPath, '-Mapping', $MappingPath, '-OutputDir', $errorDir) 2>&1 | ForEach-Object { [string]$_ })
$missingDataExit = $LASTEXITCODE
foreach ($line in $missingDataText) { Write-Host "      $line" }
Assert-That ($missingDataExit -eq 1) 'a missing -Data exits with 1'
Assert-That (($missingDataText -join "`n") -match 'missing -Data') 'the missing -Data is named on stderr'
Assert-That (($missingDataText -join "`n") -notmatch 'semicolon-delimited') 'the missing -Data message is format-neutral (no CSV-only wording)'

# -------------------------------------------------------------------------------------------------------------------- #
# Ergebnisse mit iText zurücklesen (echte Assemblies aus lib\, keine Mocks)

. (Join-Path $repoRoot 'functions' 'Import-iText.ps1')
. (Join-Path $repoRoot 'functions' 'Get-PdfFieldNames.ps1')
Import-iText | Out-Null

# Fall 5a: Geglättete Ausgabe enthält kein AcroForm mehr.
$flattenedFields = @(Get-PdfFieldNames -Path (Join-Path $flattenedDir 'test_filled_1.pdf'))
Assert-That ($flattenedFields.Count -eq 0) 'flattening leaves no AcroForm fields in the output'

# Fall 5b: Editierbare Ausgabe trägt die Werte aus data.csv - inklusive der Umlaute (UTF-8), der
# Checkbox-Werte ohne PDF-Schrägstrich (Yes/Off) und des Kombinationsfelds (Auswahl "Eintrag2").
Write-Host 'Field values read back from the editable output:'
$expectedValues = [ordered]@{
    'Textfeld 1'         = 'ä ü ö é à hallööchen'
    'Markierfeld 1'      = 'Yes'
    'Markierfeld 2'      = 'Off'
    'Textfeld 2'         = 'Donald Duck'
    'Kombinationsfeld 1' = 'Eintrag2'
}
foreach ($field in $expectedValues.Keys) {
    $actual = Get-PdfFieldValue -Path $editablePdf -Field $field
    Assert-That ($actual -eq $expectedValues[$field]) "$field = '$($expectedValues[$field])' (got '$actual')"
}

# Fall 5c: Erweitertes Mapping — concat, value und map landen im editierbaren Output.
Write-Host 'Field values read back from the extended-mapping output:'
$expectedExtended = [ordered]@{
    'Textfeld 1'         = 'ä ü ö é à hallööchen | Donald Duck'
    'Textfeld 2'         = 'Festwert aus dem Mapping'
    'Markierfeld 1'      = 'Yes'
    'Markierfeld 2'      = 'Off'
    'Kombinationsfeld 1' = 'Eintrag2'
}
foreach ($field in $expectedExtended.Keys) {
    $actual = Get-PdfFieldValue -Path $extendedPdf -Field $field
    Assert-That ($actual -eq $expectedExtended[$field]) "$field = '$($expectedExtended[$field])' (got '$actual')"
}

# Fall 6: Die Vorlage bleibt unverändert (SHA256 vor und nach den Läufen).
$templateHashAfter = (Get-FileHash -LiteralPath $PdfPath -Algorithm SHA256).Hash
Assert-That ($templateHashAfter -eq $templateHashBefore) 'the template PDF is unchanged'

# -------------------------------------------------------------------------------------------------------------------- #

# Solange eine Prüfung fehlgeschlagen ist: Exitcode 1 und Ausgaben behalten, sonst aufräumen.
if ($script:failures -gt 0) {
    [Console]::Error.WriteLine("Error: $($script:failures) check(s) failed. Outputs kept in '$runRoot'.")
    exit 1
}

Write-Host 'All checks passed.'
if ($ownsRunDirectory -and -not $KeepOutput) {
    Remove-Item -LiteralPath $runRoot -Recurse -Force -ErrorAction SilentlyContinue
}
else {
    Write-Host "Outputs kept in '$runRoot'."
}
exit 0
