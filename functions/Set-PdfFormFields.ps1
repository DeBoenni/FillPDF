# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Set-PdfFormFields {
    <#
    .SYNOPSIS
        Füllt die AcroForm-Felder einer PDF-Datei und schreibt das Ergebnis in eine neue PDF.

    .DESCRIPTION
        Öffnet die PDF-Datei über iText, prüft zunächst, dass alle in Data
        übergebenen Feldnamen im AcroForm der Datei existieren (unbekannte
        Namen lösen einen Fehler aus), setzt dann die Werte und schreibt das
        Ergebnis nach OutputPath. Die Eingabedatei wird nie überschrieben: Lösen Path und
        OutputPath dieselbe Datei auf, wird vor jedem Schreibzugriff ein Fehler ausgelöst.
        Werte für Checkbox-/Radiofelder (/Btn) können in PDF-Namensnotation
        ("/Yes", "/Off") übergeben werden; der führende Schrägstrich wird für
        /Btn-Felder entfernt. Die Formularfelder werden nach dem Befüllen
        standardmäßig geglättet; mit -FlattenFields:$false bleibt das AcroForm
        editierbar. Setzt voraus, dass die iText-Assemblies zuvor
        geladen wurden (Import-iText.ps1 dot-sourcen und Import-iText aufrufen).

    .PARAMETER Path
        Pfad zur PDF-Datei.

    .PARAMETER Data
        Abbildung PDF-Feldname -> Feldwert als Zeichenkette.

    .PARAMETER OutputPath
        Pfad der Ausgabe-PDF. Muss sich von Path unterscheiden.

    .PARAMETER FlattenFields
        Glättet die Formularfelder nach dem Befüllen (Standard: $true). Mit
        -FlattenFields:$false bleibt das AcroForm im Ergebnis erhalten und
        editierbar.

    .OUTPUTS
        Keine. Die gefüllte PDF wird unter OutputPath gespeichert.
    #>
    [CmdletBinding()]
    param(
        [string]$Path,
        [System.Collections.IDictionary]$Data,
        [string]$OutputPath,
        [bool]$FlattenFields = $true
    )

    # Die Eingabedatei wird nie überschrieben: 
    # Die Pfade werden normalisiert, so wie PdfReader/PdfWriter file streams die Pfade nutzen würden.
    # Anschließend wird getestet, ob die Pfade übereinstimen und ein sauberer Fehler geschmissen.
    # GetFullPath ohne Basis löst relativ zur Prozess-CWD auf, genau wie die Dateizugriffe von PdfReader/PdfWriter.
    $resolvedPath = [System.IO.Path]::GetFullPath($Path)
    $resolvedOutputPath = [System.IO.Path]::GetFullPath($OutputPath)
    $pathComparison = if ($IsWindows) { 
        # kulturunabhängiger Zeichenfolgenvergleich ohne Beachtung der Groß-/Kleinschreibung unter Windows
        [System.StringComparison]::OrdinalIgnoreCase 
    }
    else { 
        [System.StringComparison]::Ordinal
    }

    if ([string]::Equals($resolvedOutputPath, $resolvedPath, $pathComparison)) {
        throw "OutputPath must differ from Path: '$OutputPath' would overwrite the input PDF."
    }

    $fieldNames = @(Get-PdfFieldNames -Path $Path)
    $unknown = @($Data.Keys | Where-Object { $fieldNames -notcontains $_ })
    if ($unknown.Count -gt 0) {
        throw "field(s) not found in PDF: $($unknown | Sort-Object | Join-String -Separator ', ')"
    }

    $doc = [iText.Kernel.Pdf.PdfDocument]::new(
        [iText.Kernel.Pdf.PdfReader]::new($Path),
        [iText.Kernel.Pdf.PdfWriter]::new($OutputPath))
        
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        if ($null -eq $form) { throw "No AcroForm found in '$Path'." }
        foreach ($key in $Data.Keys) {
            $field = $form.GetField([string]$key)
            if ($null -ne $field) {
                $value = [string]$Data[$key]
                # Checkbox-/Radio-Werte in der CSV nutzen PDF-Namensnotation ("/Yes", "/Off").
                # Der führende Schrägstrich wird entfernt, damit der Wert den Appearance-States
                # des Feldes entspricht.
                if (([string]$field.GetFormType() -eq '/Btn') -and $value.StartsWith('/')) {
                    $value = $value.Substring(1)
                }
                [void]$field.SetValue($value)
            }
        }
        # Grundlinien der Auswahlfelder (/Ch) reparieren, bevor geglättet wird —
        # iText platziert kurze/niedrige Widgets unterhalb der Unterkante (negativer Td-y-Wert).
        $repairedAppearances = Update-ChoiceFieldAppearances -Form $form
        if ($repairedAppearances -gt 0) {
            Write-Verbose "repaired $repairedAppearances choice-field appearance baseline(s)"
        }
        if ($FlattenFields) {
            $form.FlattenFields()
        }
    }
    finally {
        $doc.Close()
    }
}
