#Requires -Version 7.0

<#
.SYNOPSIS
    Füllt eine PDF-Formularvorlage mit den Zeilen einer CSV- oder Excel-Datei.

.DESCRIPTION
    Einstiegspunkt von FillPDF: lädt die Funktionsbibliothek aus functions\,
    iText und dessen Abhängigkeiten aus lib\ und schreibt anschließend je
    Datenzeile eine gefüllte PDF in das Ausgabeverzeichnis.

    Jeder Lauf wird automatisch in einem eigenen pwsh-Prozess ausgeführt
    (Prozessisolation). Grund: iText löst in einem langlebigen Prozess nach
    genügend Layout-Aufrufen reproduzierbar NullReferenceExceptions aus
    (JIT-Problem der Laufzeit, siehe
    docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md
    und docs/adr/0004-isolate-fill-run-in-child-process.md). Aufruf, Ausgabe
    und Exitcodes bleiben unverändert; die Isolation lässt sich über die
    Umgebungsvariable FILLPDF_ISOLATED=1 umgehen.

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
    (column/variable/env/value/concat, dateFormat, separator, map — ADR 0007).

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
    Eine PDF je Datenzeile, benannt <Vorlagenname>_filled_<Zeilennummer>.pdf.

.NOTES
    Exitcodes: 0, wenn jede Zeile geschrieben wurde, 1 bei ungültiger Eingabe oder einer
    fehlgeschlagenen Zeile. Fehlermeldungen gehen nach stderr und enthalten nie Feldwerte.

    Prozessisolation (ADR 0004): Objekt-Parameter werden für den Kindprozess zu JSON
    serialisiert und inline übergeben; zu lange Payloads (Kommandozeilen-Limit ~32k)
    werden in eine temporäre JSON-Datei ausgelagert, deren Pfad über die Umgebungsvariable
    FILLPDF_JSON_<PARAMETER> an den Kindprozess geht (Datei wird nach dem Lauf gelöscht).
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

# Serialisier-Helper für die Prozessisolation vorab laden (der Relaunch-Block braucht ihn,
# bevor die Funktionsbibliothek komplett geladen ist).
. (Join-Path $PSScriptRoot 'functions' 'ConvertTo-JsonArgument.ps1')

# ---------------------------------------------------------------------------------------------------------------- #
<#
Prozessisolation (ADR 0004): iText stürzt in langlebigen Prozessen nach genügend
Layout-Aufrufen durch einen JIT-Fehler der .NET-Laufzeit ab (Analyse:
docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md). Jeder Lauf wird deshalb
an einen eigenen pwsh-Kindprozess delegiert.
#>

if ($env:FILLPDF_ISOLATED -ne '1') {

    $pwshExe = [Environment]::ProcessPath
    if (-not $pwshExe) {

        # Ohne Prozesspfad keine Isolation möglich: Lauf in diesem Prozess fortsetzen.
        Write-Verbose 'process path unavailable, continuing without isolation'

    }
    else {

        Write-Verbose 'relaunching in an isolated child process'
        # Gebundene Parameter 1:1 weiterreichen; Schalter nur als -Name bzw. -Name:$false.
        # Zeichenketten (Pfade, inline-JSON) gehen unverändert durch; Objekt-Parameter werden
        # zu JSON serialisiert (inline, bei Überlänge als Temp-Datei + Umgebungsvariable).
        $childArguments = @('-NoProfile', '-File', $PSCommandPath)
        $spillFiles = @()
        $spillEnvVars = @()
        foreach ($boundParameter in $PSBoundParameters.GetEnumerator()) {

            if ($boundParameter.Value -is [System.Management.Automation.SwitchParameter]) {

                if ($boundParameter.Value.IsPresent) {
                    $childArguments += "-$($boundParameter.Key)"
                }
                else {
                    $childArguments += "-$($boundParameter.Key):`$false"
                }
            }
            elseif ($boundParameter.Value -is [bool]) {

                if ($boundParameter.Value) {
                    $childArguments += "-$($boundParameter.Key)"
                }
                else {
                    $childArguments += "-$($boundParameter.Key):`$false"
                }
            }
            elseif ($boundParameter.Value -is [string]) {

                $childArguments += "-$($boundParameter.Key)"
                $childArguments += $boundParameter.Value
            }
            else {

                # Objekt-Parameter serialisieren: inline als JSON, bei Überlänge als
                # Temp-Datei + Umgebungsvariable (dann wird der Parameter nicht gebunden).
                $forwarded = ConvertTo-JsonArgument -Name $boundParameter.Key -Value $boundParameter.Value
                if ($null -ne $forwarded.Text) {

                    $childArguments += "-$($boundParameter.Key)"
                    $childArguments += $forwarded.Text
                }
                else {

                    # Payload zu lang für die Kommandozeile: nicht als Parameter übergeben,
                    # sondern Temp-Datei-Pfad über die Umgebung (FILLPDF_JSON_<NAME>).
                    $spillFiles += $forwarded.SpillFile
                    $spillEnvVars += $forwarded.EnvVar
                }
            }
        }

        # Guard-Variable: verhindert, dass sich der Kindprozess erneut startet.
        $previousIsolated = $env:FILLPDF_ISOLATED
        $env:FILLPDF_ISOLATED = '1'
        try {

            & $pwshExe @childArguments
            $childExitCode = $LASTEXITCODE
        }
        finally {

            # Umgebung des Aufrufers unverändert lassen.
            if ($null -eq $previousIsolated) {
                Remove-Item Env:FILLPDF_ISOLATED -ErrorAction SilentlyContinue
            }
            else {
                $env:FILLPDF_ISOLATED = $previousIsolated
            }
            # Tempäre Payload-Dateien des Kindprozesses nach dem Lauf löschen und die
            # gesetzten Umgebungsvariablen wieder entfernen (Eltern-Umgebung unverändert lassen).
            foreach ($spillFile in $spillFiles) {
                Remove-Item -LiteralPath $spillFile -Force -ErrorAction SilentlyContinue
            }
            foreach ($spillEnvVar in $spillEnvVars) {
                Remove-Item -Path "Env:$spillEnvVar" -ErrorAction SilentlyContinue
            }
        }
        # Exitcode des isolierten Laufs propagieren.
        exit $childExitCode
    }
}

try {
    # ---------------------------------------------------------------------------------------------------------------- #
    # Objekt-Parameter, die der Aufrufer wegen der Kommandozeilen-Länge als Temp-Datei übergeben
    # hat (Umgebungsvariable FILLPDF_JSON_<PARAMETER>), jetzt einlesen und aufräumen. Gilt nur
    # für nicht gebundene Parameter — gebundene Parameter "gewinnen".

    foreach ($payloadParam in @('Data', 'Mapping', 'Variables')) {

        $payloadEnvName = 'FILLPDF_JSON_' + $payloadParam.ToUpperInvariant()
        $payloadPath = [Environment]::GetEnvironmentVariable($payloadEnvName)
        # Nur für nicht gebundene Parameter: gebundene Parameter "gewinnen", damit eine vererbte
        # Umgebungsvariable nichts überschreibt.
        if ($payloadPath -and -not $PSBoundParameters.ContainsKey($payloadParam)) {

            if (-not (Test-Path -LiteralPath $payloadPath -PathType Leaf)) {
                throw "$payloadEnvName points to a missing file: '$payloadPath'"
            }
            $resolvedPayload = (Resolve-Path -LiteralPath $payloadPath).Path
            try {
                Set-Variable -Name $payloadParam -Value (Get-Content -LiteralPath $resolvedPayload -Raw | ConvertFrom-Json -AsHashtable)
            }
            finally {
                Remove-Item -LiteralPath $resolvedPayload -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "Env:$payloadEnvName" -ErrorAction SilentlyContinue
            }
        }
    }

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

    # iText und dessen Abhängigkeiten importieren
    $loadedAssemblies = @(Import-iText)
    Write-Verbose "iText assemblies loaded: $($loadedAssemblies -join ', ')"

    # Mapping normalisieren (Pfad | JSON-Zeichenkette | Objekt) und validieren — fehlerhafte
    # Einträge (z. B. ungültiges dateFormat) werfen hier, bevor eine PDF geschrieben wird.
    $fieldToColumn = Resolve-Mapping -Mapping $Mapping

    # Gemappte Namen müssen in der Vorlage existieren - einmal vorab scheitern statt pro Zeile.
    $pdfFields = @(Get-PdfFieldNames -Path $templatePath)
    if ($pdfFields.Count -eq 0) {

        throw "no AcroForm fields found in template: '$templatePath'"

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
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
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
    foreach ($row in $rows) {

        $rowIndex++
        # Pro Zeile: Mapping-Einträge zu Feldwerten auflösen, dann die PDF schreiben.
        $fieldValues = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn -Variables $variablesTable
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
