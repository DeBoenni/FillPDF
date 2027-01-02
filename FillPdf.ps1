# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.6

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

    -Data, -Mapping und -Variables akzeptieren jeweils einen Pfad, eine rohe
    JSON-Zeichenkette oder ein direkt übergebenes Objekt (siehe ADR 0007):
    -Data als Array von Zeilenobjekten (oder ein einzelnes Objekt = eine Zeile),
    -Mapping als Objekt PDF-Feldname -> Eintrag, -Variables als Objekt mit
    pro-Lauf-Werten. Das Mapping übersetzt PDF-Feldnamen in die Quelle ihres
    Werts: Spalte der Datendatei (Kurzform: "Feld": "Spalte"), { "variable":
    "…" } aus -Variables, { "env": "…" } aus der Umgebung, { "value": "…" }
    als Literal, { "concat": […] } für zusammengesetzte Werte, mit den
    Modifikatoren dateFormat (pro Feld, z. B. "dd.MM.yyyy" für XLSX-Datumswerte)
    und map (strikte Übersetzung z. B. { "ja": "/Yes" }).

.PARAMETER Template
    Pfad zur AcroForm-PDF-Vorlage.

.PARAMETER Data
    Datenquelle: Pfad zu einer Datendatei, rohe JSON-Zeichenkette mit den
    Datenzeilen oder ein Objekt (Array von Zeilenobjekten bzw. ein einzelnes
    Objekt für eine Zeile).

    Unterstützte Dateiformate:

    - CSV: semikolongetrennt; die erste nicht leere Zeile enthält die
      Spaltennamen. Die Codierung wird über -EncodingName festgelegt.

    - XLSX: Die erste Zeile enthält die Spaltennamen. Es wird ausschließlich
      das erste Arbeitsblatt der Arbeitsmappe gelesen.

    Jede Datenzeile erzeugt ein Ausgabedokument. Eine leere Zeilenmenge aus
    Objekt/JSON-Eingabe schreibt 0 PDFs ("Done: 0").

.PARAMETER Mapping
    Mapping-Quelle: Pfad zu einer JSON-Mapping-Datei, rohe JSON-Zeichenkette
    oder Mapping-Objekt. Schlüssel ist der PDF-Feldname, Wert entweder der
    Spaltenname (Kurzform) oder ein Objekt mit Quelle und Modifikatoren
    (column/variable/env/value/concat/counter, dateFormat, separator, map —
    ADR 0007). Zusätzlich gibt es den reservierten Schlüssel _fileName: Sein
    Wert ist ein normaler Eintrag und legt den Namen der Ausgabedatei pro Zeile
    fest (z. B. concat aus Spalte + counter mit pad); der aufgelöste Name wird
    bereinigt, auf 200 Zeichen begrenzt, mit .pdf end-normalisiert und auf das
    Ausgabeverzeichnis beschränkt, bevor geschrieben wird (ADR 0009). Ohne
    _fileName bleibt die Benennung <Vorlagenname>_filled_<Zeilennummer>.pdf.

.PARAMETER Variables
    Optionale pro-Lauf-Werte als Objekt (Hashtabelle/PSCustomObject), als
    JSON-Zeichenkette oder als Pfad zu einer JSON-Datei. Einträge mit der
    Quelle { "variable": "Name" } im Mapping lösen sich daraus auf.

.PARAMETER OutputDir
    Verzeichnis, in das die gefüllten PDFs geschrieben werden; wird bei Bedarf angelegt.
    Standard: out\ neben diesem Skript. Gleichnamige Dateien eines früheren Laufs werden
    überschrieben.

.PARAMETER EncodingName
    Zeichencodierung der CSV-Datendatei, zum Beispiel utf-8,
    windows-1252 oder iso-8859-1.

    Der Parameter wird ausschließlich bei CSV-Dateien verwendet und hat
    bei XLSX-Dateien und Objekteingaben keine Auswirkung.

    Standard: utf-8.

.PARAMETER NoFlatten
    Lässt das AcroForm in den Ausgabe-PDFs editierbar, statt es zu glätten.

.OUTPUTS
    Eine PDF je Datenzeile, benannt <Vorlagenname>_filled_<Zeilennummer>.pdf — oder,
    wenn das Mapping den reservierten Schlüssel _fileName enthält, mit dem dort
    aufgelösten und abgesicherten Namen (immer mit der Endung .pdf). Eine
    Namenkollision innerhalb eines Laufs beendet den Lauf mit Exitcode 1.

.NOTES
    Exitcodes: 0, wenn jede Zeile geschrieben wurde, 1 bei ungültiger Eingabe oder einer
    fehlgeschlagenen Zeile. Fehlermeldungen gehen nach stderr und enthalten nie Feldwerte.

    Unterstützte Laufzeit: PowerShell 7.6 LTS (.NET 10) oder pwsh 7.7.1+ (.NET 11.0.1+);
    .NET 11.0.0 (pwsh 7.7.0) wird mit sauberem Fehler abgelehnt (siehe
    docs/analyses/ERROR_setvalue-nre/ und ADR 0012).
#>
[CmdletBinding()]
param(
    [string]$Template,
    [object]$Data,
    [object]$Mapping,
    [object]$Variables,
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
    if (-not $Data) { throw 'missing -Data: path to a CSV/XLSX data file, a JSON string or a row object is required' }
    if (-not $Mapping) { throw 'missing -Mapping: path to a JSON mapping file, a JSON string or a mapping object is required' }

    if (-not (Test-Path -LiteralPath $Template -PathType Leaf)) {
        throw "template PDF not found: '$Template'"
    }
    $templatePath = (Resolve-Path -LiteralPath $Template).Path

    # ---------------------------------------------------------------------------------------------------------------- #
    # Tools importieren

    # Funktionsbibliothek laden
    Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions' '*.ps1') -File | ForEach-Object { . $_.FullName }

    # Laufzeit prüfen: genau .NET 11.0.0 (pwsh 7.7.0) wird abgelehnt — dort miscompiliert der
    # JIT iTexts SetValue (ADR 0012); .NET 10 (pwsh 7.6 LTS) und .NET 11.0.1+ (pwsh 7.7.1+)
    # sind unterstützt. Sauberer Fehler vor jeder iText-Arbeit.
    if (-not (Test-SupportedRuntime)) {
        throw ("unsupported runtime: {0} — .NET 11.0.0 (pwsh 7.7.0) breaks iText SetValue through a JIT miscompilation " -f [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription) +
              '(see docs/analyses/ERROR_setvalue-nre/ and ADR 0012); use PowerShell 7.6 LTS (.NET 10) or pwsh 7.7.1+ (.NET 11.0.1+)'
    }

    # iText und dessen Abhängigkeiten importieren
    $loadedAssemblies = @(Import-iText)
    Write-Verbose "iText assemblies loaded: $($loadedAssemblies -join ', ')"

    # Mapping normalisieren (Pfad | JSON-Zeichenkette | Objekt) und validieren — fehlerhafte
    # Einträge (z. B. ungültiges dateFormat) werfen hier, bevor eine PDF geschrieben wird.
    # Der reservierte Schlüssel _fileName (Name der Ausgabedatei, ADR 0009) wird dabei in
    # $fileNameSpec ausgelagert und landet nicht in der Feldtabelle.
    $fileNameSpec = $null
    $fieldToColumn = Resolve-Mapping -Mapping $Mapping -FileNameSpec ([ref]$fileNameSpec)

    # Gemappte Namen müssen in der Vorlage existieren - einmal vorab scheitern statt pro Zeile.
    $pdfFields = @(Get-PdfFieldNames -Path $templatePath)
    if ($pdfFields.Count -eq 0) {

        throw "no AcroForm fields found in template: '$templatePath'"

    }
    # Mehrdeutigkeit: reservierter Mapping-Schlüssel _fileName UND ein PDF-Feld, das
    # wörtlich _fileName heißt, lassen sich nicht unterscheiden.
    if ($null -ne $fileNameSpec -and $pdfFields -contains '_fileName') {

        throw "ambiguous mapping key '_fileName': the template has a PDF field with the same name"

    }
    $unknownFields = @($fieldToColumn.Keys | Where-Object { $pdfFields -notcontains $_ } | Sort-Object)
    if ($unknownFields.Count -gt 0) {

        throw "mapping refers to field(s) not present in the PDF: $($unknownFields -join ', ')"

    }

    # Output-Pfad prüfen
    # wenn keiner gegeben wird, wird ein Ordner "out" im selben Verzeichnis wie das auszuführende Skript erstellt
    if (-not $OutputDir) {
        $OutputDir = Join-Path $PSScriptRoot 'out' 
    }
    # wenn es eine Datei ist
    if (Test-Path -LiteralPath $OutputDir -PathType Leaf) {
        throw "output directory path is a file: '$OutputDir'"
    }
    # wenn es dieses Verzeichnis noch nicht gibt
    if (-not (Test-Path -LiteralPath $OutputDir)) {
        # New-Item kennt keinen -LiteralPath-Parameter und wertet -Path als Wildcard aus
        # (CWE-73); CreateDirectory nimmt den Pfad wörtlich und legt fehlende
        # Zwischenordner gleich mit an. GetFullPath macht den Pfad absolut bezogen auf
        # $PWD, damit CreateDirectory (Prozess-CWD) und Resolve-Path ($PWD) dasselbe meinen.
        [void][System.IO.Directory]::CreateDirectory(
            [System.IO.Path]::GetFullPath($OutputDir, $PWD.ProviderPath))
    }
    # vollständiger Pfad
    $outputRoot = (Resolve-Path -LiteralPath $OutputDir).Path

    # ---------------------------------------------------------------------------------------------------------------- #
    # Datenimport: Pfad (CSV/XLSX nach Endung) | JSON-Zeichenkette | Objekt (Array oder eine Zeile)

    # Schritt 1: Zeichenkette, die ein vorhandener Pfad ist -> Datendatei; das Format
    # bestimmt die Endung (.csv / .xlsx), der Dateiinhalt wird nicht inspiziert.
    if ($Data -is [string] -and (Test-Path -LiteralPath $Data -PathType Leaf)) {

        $dataPath = (Resolve-Path -LiteralPath $Data).Path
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
    }
    else {

        # Schritt 2: sonst JSON-Zeichenkette oder Objekt -> Zeilen normalisieren. Ein einzelnes
        # Objekt bedeutet genau eine Zeile; eine Hashtabelle-Zeile wird zu [pscustomobject]
        # gecastet, damit $Row.PSObject.Properties[...] in ConvertTo-FieldMap greift.
        $dataInput = Resolve-JsonInput -InputObject $Data -ParameterName 'Data'
        if ($null -eq $dataInput) {

            # '[]' parst zu $null (leeres Array entrollt in der Pipeline): leere Zeilenmenge,
            # schreibt 0 PDFs. Sonst ist die Eingabe ungültig.
            if ($Data -is [string] -and $Data.Trim() -match '^\[\s*\]$') {

                $rawRows = @()

            }
            else {

                throw 'missing -Data: path to a CSV/XLSX data file, a JSON string or a row object is required'

            }
        }
        elseif ($dataInput -is [array]) {

            $rawRows = @($dataInput)

        }
        elseif ($dataInput -is [System.Collections.IDictionary] -or $dataInput -is [pscustomobject]) {

            # Ein einzelnes Objekt bedeutet genau eine Zeile.
            $rawRows = @($dataInput)

        }
        else {

            throw "invalid -Data: expected an array of row objects or a single row object, got $($dataInput.GetType().Name)"

        }
        $rows = @(foreach ($rawRow in $rawRows) {
            if ($rawRow -is [System.Collections.IDictionary]) { [pscustomobject]$rawRow }
            elseif ($rawRow -is [pscustomobject]) { $rawRow }
            else { throw "invalid -Data row: expected an object, got $($rawRow.GetType().Name)" }
        })
    }

    # ---------------------------------------------------------------------------------------------------------------- #
    # -Variables normalisieren (Pfad | JSON-Zeichenkette | Objekt) zu einer Hashtabelle

    # -Variables normalisieren (Pfad | JSON-Zeichenkette | Objekt) zur Hashtabelle, die die
    # 'variable'-Quellen im Mapping auflöst.
    $variablesTable = $null
    if ($null -ne $Variables) {

        $variablesInput = Resolve-JsonInput -InputObject $Variables -ParameterName 'Variables'
        if ($variablesInput -is [System.Collections.IDictionary]) {

            $variablesTable = $variablesInput

        }
        elseif ($variablesInput -is [pscustomobject]) {

            $variablesTable = [ordered]@{}
            foreach ($property in $variablesInput.PSObject.Properties) { $variablesTable[$property.Name] = $property.Value }

        }
        else {

            throw "invalid -Variables: expected an object (hashtable/PSCustomObject) or a JSON object, got $($variablesInput.GetType().Name)"

        }
    }

    # ---------------------------------------------------------------------------------------------------------------- #
    # Eine gefüllte PDF je Datenzeile

    $unmappedFields = @($pdfFields | Where-Object { $fieldToColumn.Keys -notcontains $_ })
    if ($unmappedFields.Count -gt 0) {

        Write-Host "Note: $($unmappedFields.Count) PDF field(s) without a mapping entry stay empty: $($unmappedFields -join ', ')"

    }

    # PDF-Vorlage laden
    $templateFileName = [System.IO.Path]::GetFileNameWithoutExtension($templatePath)
    $rowIndex = 0
    # Ausgabepfade dieses Laufs: eine Kollision innerhalb des Laufs ist ein harter Fehler
    # (kein Überschreiben); Dateien früherer Läufe werden wie bisher überschrieben.
    $seenOutputPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($row in $rows) {

        $rowIndex++
        # Pro Zeile: Mapping-Einträge zu Feldwerten auflösen, dann die PDF schreiben.
        $fieldValues = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn -Variables $variablesTable -RowIndex $rowIndex
        # Name der Output-Datei festlegen: mit _fileName-Spezifikation den Namen über die
        # gleiche Eintrags-Pipeline auflösen und absichern (ein Eintrag, Schlüssel _fileName);
        # ohne Spezifikation bleibt das bisherige Format byte-identisch.
        if ($null -ne $fileNameSpec) {

            try {
                $fileNameValues = ConvertTo-FieldMap -Row $row -FieldToColumn @{ '_fileName' = $fileNameSpec } -Variables $variablesTable -RowIndex $rowIndex
                $outputPath = ConvertTo-SafeOutputPath -OutputRoot $outputRoot -Name ([string]$fileNameValues['_fileName'])
            }
            catch {
                # Nur die Zeilennummer voranstellen — niemals den aufgelösten Namen (PII).
                throw "row ${rowIndex}: $($_.Exception.Message)"
            }
        }
        else {
            $outputPath = Join-Path $outputRoot ('{0}_filled_{1}.pdf' -f $templateFileName, $rowIndex)
        }
        if (-not $seenOutputPaths.Add($outputPath)) {

            throw "row ${rowIndex}: output file name collision - another row of this run resolves to the same output path (no overwrite within a run)"
        }
        Set-PdfFormFields -Path $templatePath -Data $fieldValues -OutputPath $outputPath -FlattenFields:(-not $NoFlatten)
        Write-Host "Row ${rowIndex}: filled $($fieldValues.Count) field(s), saved to '$outputPath'"
    }

    Write-Host "Done: $rowIndex PDF(s) written to '$outputRoot'."

}
catch {

    # Write-Error statt [Console]::Error: nur der PowerShell-Fehlerstrom landet auch bei
    # in-process-Aufruf (2>&1) in der Ausgabe; als -File-Kindprozess geht er auf stderr.
    Write-Error -Message "Error: $($_.Exception.Message)" -ErrorAction Continue
    exit 1
}
