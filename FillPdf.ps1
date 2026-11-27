#!/usr/bin/env pwsh
#Requires -Version 7.0

<#
.SYNOPSIS
    Füllt eine PDF-Formularvorlage mit den Zeilen einer CSV- oder Excel-Datei.

.DESCRIPTION
    Einstiegspunkt von FillPDF: lädt die Funktionsbibliothek aus functions\,
    iText und dessen Abhängigkeiten aus lib\ und schreibt anschließend je
    Datenzeile eine gefüllte PDF in das Ausgabeverzeichnis.

    Als Datendateien werden semikolongetrennte CSV-Dateien und Excel-Dateien
    im XLSX-Format unterstützt.

    Bei XLSX-Dateien wird ausschließlich das erste Arbeitsblatt gelesen.
    Bei CSV-Dateien kann die Zeichencodierung über -EncodingName festgelegt
    werden.

    Die Mapping-Datei ist JSON und übersetzt PDF-Feldnamen in die
    Spaltennamen der Datendatei.

.PARAMETER Template
    Pfad zur AcroForm-PDF-Vorlage.

.PARAMETER Data
    Pfad zur Datendatei.

    Unterstützte Formate:

    - CSV: semikolongetrennt; die erste nicht leere Zeile enthält die
      Spaltennamen. Die Codierung wird über -EncodingName festgelegt.

    - XLSX: Die erste Zeile enthält die Spaltennamen. Es wird ausschließlich
      das erste Arbeitsblatt der Arbeitsmappe gelesen.

    Jede Datenzeile erzeugt ein Ausgabedokument.

.PARAMETER Mapping
    Pfad zur JSON-Mapping-Datei: PDF-Feldname -> Spaltenname der Datendatei.

.PARAMETER OutputDir
    Verzeichnis, in das die gefüllten PDFs geschrieben werden; wird bei Bedarf angelegt.
    Standard: out\ neben diesem Skript. Gleichnamige Dateien eines früheren Laufs werden
    überschrieben.

.PARAMETER EncodingName
    Zeichencodierung der CSV-Datendatei, zum Beispiel utf-8,
    windows-1252 oder iso-8859-1.

    Der Parameter wird ausschließlich bei CSV-Dateien verwendet und hat
    bei XLSX-Dateien keine Auswirkung.

    Standard: utf-8.

.PARAMETER NoFlatten
    Lässt das AcroForm in den Ausgabe-PDFs editierbar, statt es zu glätten.

.OUTPUTS
    Eine PDF je Datenzeile, benannt <Vorlagenname>_filled_<Zeilennummer>.pdf.

.NOTES
    Exitcodes: 0, wenn jede Zeile geschrieben wurde, 1 bei ungültiger Eingabe oder einer
    fehlgeschlagenen Zeile. Fehlermeldungen gehen nach stderr und enthalten nie Feldwerte.
#>
[CmdletBinding()]
param(
    [string]$Template,
    [string]$Data,
    [string]$Mapping,
    [string]$OutputDir,
    [string]$EncodingName = 'utf-8',
    [switch]$NoFlatten
)

$ErrorActionPreference = 'Stop'

try {
    # ---------------------------------------------------------------------------------------------------------------- #
    # Eingabevalidierung (Pfade und Dateien sind nicht vertrauenswürdig; siehe
    # .vibe/references/security-checklist.md)

    if (-not $Template) { throw 'missing -Template: path to the PDF form template is required' }
    if (-not $Data) { throw 'missing -Data: path to the semicolon-delimited CSV file is required' }
    if (-not $Mapping) { throw 'missing -Mapping: path to the JSON mapping file is required' }

    foreach ($source in @(
            [pscustomobject]@{ Name = 'template PDF'; Path = $Template }
            [pscustomobject]@{ Name = 'data file'; Path = $Data }
            [pscustomobject]@{ Name = 'mapping file'; Path = $Mapping }
        )) {
        if (-not (Test-Path -LiteralPath $source.Path -PathType Leaf)) {
            throw "$($source.Name) not found: '$($source.Path)'"
        }
    }

    $templatePath = (Resolve-Path -LiteralPath $Template).Path
    $dataPath = (Resolve-Path -LiteralPath $Data).Path
    $mappingPath = (Resolve-Path -LiteralPath $Mapping).Path

    # PDF-Feldname -> Spaltenname der Datendatei.
    $fieldToColumn = Get-Content -LiteralPath $mappingPath -Raw | ConvertFrom-Json -AsHashtable
    if ($null -eq $fieldToColumn -or $fieldToColumn.Count -eq 0) {
        throw "mapping file has no entries: '$mappingPath'"
    }

    # ---------------------------------------------------------------------------------------------------------------- #
    # Funktionsbibliothek, dann iText und dessen Abhängigkeiten

    Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions' '*.ps1') -File | ForEach-Object { . $_.FullName }

    $loadedAssemblies = @(Import-iText)
    Write-Verbose "iText assemblies loaded: $($loadedAssemblies -join ', ')"

    # Gemappte Namen müssen in der Vorlage existieren - einmal vorab scheitern statt pro Zeile.
    $pdfFields = @(Get-PdfFieldNames -Path $templatePath)
    if ($pdfFields.Count -eq 0) {
        throw "no AcroForm fields found in template: '$templatePath'"
    }
    $unknownFields = @($fieldToColumn.Keys | Where-Object { $pdfFields -notcontains $_ } | Sort-Object)
    if ($unknownFields.Count -gt 0) {
        throw "mapping refers to field(s) not present in the PDF: $($unknownFields -join ', ')"
    }

    if (-not $OutputDir) { $OutputDir = Join-Path $PSScriptRoot 'out' }
    if (Test-Path -LiteralPath $OutputDir -PathType Leaf) {
        throw "output directory path is a file: '$OutputDir'"
    }
    if (-not (Test-Path -LiteralPath $OutputDir)) {
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    }
    $outputRoot = (Resolve-Path -LiteralPath $OutputDir).Path

    # ---------------------------------------------------------------------------------------------------------------- #
    # Eine gefüllte PDF je Datenzeile

    # Datenimport aus Datendatei, angepasst an Dateiformat
    $dataExtension = [System.IO.Path]::GetExtension($dataPath).ToLowerInvariant()

    $rows = switch ($dataExtension) {
        '.csv' {
            @(
                Import-SemicolonCsv `
                    -Path $dataPath `
                    -EncodingName $EncodingName
            )
        }

        '.xlsx' {
            @(
                Read-ExcelData -Path $dataPath
            )
        }

        default {
            throw (
                "unsupported data file format: '{0}'; supported formats are .csv and .xlsx" `
                    -f $dataExtension
            )
        }
    }

    $unmappedFields = @($pdfFields | Where-Object { $fieldToColumn.Keys -notcontains $_ })
    if ($unmappedFields.Count -gt 0) {
        Write-Host "Note: $($unmappedFields.Count) PDF field(s) without a mapping entry stay empty: $($unmappedFields -join ', ')"
    }

    # PDF-Vorlage laden
    $templateFileName = [System.IO.Path]::GetFileNameWithoutExtension($templatePath)
    $rowIndex = 0
    foreach ($row in $rows) {
        $rowIndex++
        $fieldValues = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn
        # Name der Output-Datei festlegen
        $outputPath = Join-Path $outputRoot ('{0}_filled_{1}.pdf' -f $templateFileName, $rowIndex)
        Set-PdfFormFields -Path $templatePath -Data $fieldValues -OutputPath $outputPath -FlattenFields:(-not $NoFlatten)
        Write-Host "Row ${rowIndex}: filled $($fieldValues.Count) field(s), saved to '$outputPath'"
    }

    Write-Host "Done: $rowIndex PDF(s) written to '$outputRoot'."
}
catch {
    [Console]::Error.WriteLine("Error: $($_.Exception.Message)")
    exit 1
}
