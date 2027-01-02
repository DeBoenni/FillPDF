# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Resolve-Mapping {
    <#
    .SYNOPSIS
        Normalisiert und validiert das Mapping (Pfad, JSON-Zeichenkette oder Objekt).

    .DESCRIPTION
        Akzeptiert den -Mapping-Wert in jeder der drei Formen: Pfad zu einer JSON-Datei,
        rohe JSON-Zeichenkette oder direkt übergebenes Objekt (Hashtabelle/PSCustomObject).
        Liefert eine geordnete Hashtabelle PDF-Feldname -> normalisierter Eintrag.

        Jeder Eintrag ist entweder eine einfache Zeichenkette (Spaltenname, Kurzform —
        rückwärtskompatibel) oder ein Objekt mit genau einem Quellschlüssel:

        - column:   { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }
        - variable: { "variable": "SchoolName" }   Wert aus -Variables
        - env:      { "env": "DISTRICT" }           Prozess-Umgebungsvariable
        - value:    { "value": "Grundschule" }     Literalwert aus dem Mapping
        - concat:   { "concat": ["Vorname", "Nachname"], "separator": " " }
                    Elemente: Zeichenkette = Spalten-Kurzform, oder Objekt mit genau
                    einem der Schlüssel column/variable/env/value/counter
        - counter:  { "counter": 5 } oder { "counter": { "start": 1, "pad": 3 } }
                    Zeilennummer des aktuellen Datensatzes (start + Zeilennummer - 1,
                    start Standard 1), bei pad > 0 nullstellig auf pad Ziffern
                    aufgefüllt; wird in ConvertTo-FieldMap mit -RowIndex aufgelöst

        Reservierter Schlüssel: _fileName. Sein Wert ist ein normaler Eintrag (Kurzform
        oder Objekt) und steuert den Namen der Ausgabedatei (siehe ADR 0009 und
        FillPdf.ps1). Der Schlüssel wird vor der Feldvalidierung aus dem Mapping
        entfernt und — sofern -FileNameSpec angegeben ist — in diesen [ref]-Out-Parameter
        verschoben; ohne -FileNameSpec ist _fileName ein Fehler.

        Modifikatoren: dateFormat (nur für datumstypisierte Werte, invariante Kultur;
        wird per Probe sofort geprüft, ein ungültiges Format wirft sofort), separator
        (Standard: ein Leerzeichen), map (strikte, case-sensitiv exakte Übersetzung des
        aufgelösten Werts, z. B. { "ja": "/Yes" }). dateFormat und map auf einem Eintrag
        sind unzulässig. Unbekannte Schlüssel, mehrere Quellschlüssel und leere concat-
        Arrays werden abgelehnt. Fehlermeldungen nennen nur Feld- und Schlüsselnamen,
        niemals Werte (siehe .vibe/references/security-checklist.md).

        Setzt voraus, dass functions/Resolve-JsonInput.ps1 und functions/ConvertTo-DateString.ps1
        geladen sind (FillPdf.ps1 dot-sourct alle functions/*.ps1).

    .PARAMETER Mapping
        Pfad zu einer JSON-Mapping-Datei, rohe JSON-Zeichenkette oder Mapping-Objekt.

    .PARAMETER FileNameSpec
        Optionaler [ref]-Out-Parameter: Nimmt den normalisierten Eintrag des reservierten
        Schlüssels _fileName auf, sofern vorhanden; sonst bleibt er $null.

    .OUTPUTS
        [ordered] Hashtabelle: PDF-Feldname -> normalisierter Eintrag ([ordered] Hashtabelle
        mit genau einem Quellschlüssel und optionalen Modifikatoren). Der reservierte
        Schlüssel _fileName ist nicht Teil der Rückgabe (siehe -FileNameSpec).
    #>
    [CmdletBinding()]
    param(
        [object]$Mapping,
        [ref]$FileNameSpec
    )

    $sourceKeys = @('column', 'variable', 'env', 'value', 'concat', 'counter')
    $concatElementSourceKeys = @('column', 'variable', 'env', 'value', 'counter')
    $modifierKeys = @('dateFormat', 'separator', 'map')

    # Prüft den Wert der Quelle 'counter': Ganzzahl (Startwert) oder Objekt mit einer
    # Teilmenge von start/pad (beide Ganzzahlen, pad >= 0). Fehlermeldungen nennen nur
    # Schlüssel- und Feldnamen, niemals Werte.
    function Assert-CounterSpec {

        param(
            [object]$Value,
            [string]$Field
        )

        if ($Value -is [int] -or $Value -is [long]) { return }

        if ($Value -is [pscustomobject]) {
            $table = @{}
            foreach ($property in $Value.PSObject.Properties) { $table[$property.Name] = $property.Value }
            $Value = $table
        }

        if ($Value -is [System.Collections.IDictionary]) {
            $unknownCounterKeys = @($Value.Keys | Where-Object { $_ -notin @('start', 'pad') })
            if ($unknownCounterKeys.Count -gt 0) {
                throw "unknown key '$($unknownCounterKeys[0])' in counter object of mapping entry for field '$Field'"
            }
            foreach ($key in @($Value.Keys)) {
                if ($Value[$key] -isnot [int] -and $Value[$key] -isnot [long]) {
                    throw "invalid '$key' in counter object of mapping entry for field '$Field': must be an integer"
                }
            }
            if ($Value.Contains('pad') -and [int]$Value['pad'] -lt 0) {
                throw "invalid 'pad' in counter object of mapping entry for field '$Field': must be >= 0"
            }
            return
        }

        throw "invalid 'counter' value in mapping entry for field '$Field': must be an integer or an object with start/pad"
    }

    $pathLabel = $null
    if ($Mapping -is [string] -and (Test-Path -LiteralPath $Mapping -PathType Leaf)) {
        $pathLabel = (Resolve-Path -LiteralPath $Mapping).Path
    }

    # Schritt 1: Eingabe erkennen und parsen (Pfad | JSON-Zeichenkette | Objekt) — die
    # Erkennung selbst macht Resolve-JsonInput.
    $jsonInput = Resolve-JsonInput -InputObject $Mapping -ParameterName 'Mapping'
    if ($null -eq $jsonInput) {
        throw 'mapping has no entries'
    }

    if ($jsonInput -is [System.Collections.IDictionary]) {
        $entries = $jsonInput
    }
    elseif ($jsonInput -is [pscustomobject]) {
        $entries = [ordered]@{}
        foreach ($property in $jsonInput.PSObject.Properties) { $entries[$property.Name] = $property.Value }
    }
    else {
        throw "mapping must be an object (PDF field name -> entry), got $($jsonInput.GetType().Name)"
    }

    # Schritt 2: Die Eingabe muss eine Feld -> Eintrag-Tabelle sein; ein leeres Mapping ist ein Fehler.
    if ($entries.Count -eq 0) {
        if ($pathLabel) { throw "mapping file has no entries: '$pathLabel'" }
        throw 'mapping has no entries'
    }

    $result = [ordered]@{}
    foreach ($field in $entries.Keys) {

        # Schritt 3: pro Eintrag zuerst unbekannte Schlüssel ablehnen, dann genau einen
        # Quellschlüssel fordern.

        $entry = $entries[$field]

        if ($entry -is [string]) {
            # Kurzform: Spaltenname.
            $spec = [ordered]@{ column = $entry }
        }
        elseif ($entry -is [System.Collections.IDictionary] -or $entry -is [pscustomobject]) {

            if ($entry -is [pscustomobject]) {
                $entryTable = @{}
                foreach ($property in $entry.PSObject.Properties) { $entryTable[$property.Name] = $property.Value }
                $entry = $entryTable
            }

            $keys = @($entry.Keys)

            $unknown = @($keys | Where-Object { ($sourceKeys -notcontains $_) -and ($modifierKeys -notcontains $_) })
            if ($unknown.Count -gt 0) {
                throw "unknown key '$($unknown[0])' in mapping entry for field '$field' (allowed keys: $($sourceKeys + $modifierKeys -join ', '))"
            }

            $present = @($keys | Where-Object { $sourceKeys -contains $_ })
            if ($present.Count -ne 1) {
                throw "mapping entry must contain exactly one source key (column, variable, env, value, concat, counter), field: '$field'"
            }
            $sourceKey = $present[0]

            $spec = [ordered]@{}
            $spec[$sourceKey] = $entry[$sourceKey]

            # Schritt 4: Quellwert prüfen — column/variable/env müssen nicht-leere Zeichenketten
            # sein; concat muss ein nicht-leeres Array sein, dessen Elemente einzeln validiert werden.
            switch ($sourceKey) {

                { $_ -in @('column', 'variable', 'env') } {
                    if (-not ($spec[$sourceKey] -is [string]) -or [string]::IsNullOrWhiteSpace($spec[$sourceKey])) {
                        throw "mapping entry for field '$field': '$sourceKey' must be a non-empty string"
                    }
                }

                'counter' {
                    Assert-CounterSpec -Value $spec['counter'] -Field $field
                }

                'concat' {
                    $concatValue = $spec['concat']
                    if ($null -eq $concatValue -or -not ($concatValue -is [array]) -or @($concatValue).Count -eq 0) {
                        throw "mapping entry concat must be a non-empty array, field: '$field'"
                    }
                    $normalizedElements = @()
                    foreach ($element in @($concatValue)) {
                        if ($element -is [string]) {
                            $normalizedElements += $element
                        }
                        elseif ($element -is [System.Collections.IDictionary] -or $element -is [pscustomobject]) {
                            if ($element -is [pscustomobject]) {
                                $elementTable = @{}
                                foreach ($property in $element.PSObject.Properties) { 
                                    $elementTable[$property.Name] = $property.Value
                                }
                                $element = $elementTable
                            }
                            $elementKeys = @($element.Keys)
                            $elementSources = @($elementKeys | Where-Object { $concatElementSourceKeys -contains $_ })
                            if ($elementSources.Count -ne 1) {
                                throw "concat element must contain exactly one source key (column, variable, env, value, counter), field: '$field'"
                            }
                            $elementUnknown = @($elementKeys | Where-Object { ($sourceKeys -notcontains $_) -and ($modifierKeys -notcontains $_) })
                            if ($elementUnknown.Count -gt 0) {
                                throw "unknown key '$($elementUnknown[0])' in concat element of mapping entry for field '$field'"
                            }
                            if ($elementSources[0] -eq 'counter') {
                                Assert-CounterSpec -Value $element[$elementSources[0]] -Field $field
                            }
                            $normalizedElements += $element
                        }
                        else {
                            throw "concat element must be a string or an object, field: '$field'"
                        }
                    }
                    $spec['concat'] = $normalizedElements
                }
            }

            # Schritt 5: Modifikatoren übernehmen und validieren — dateFormat per Probe sofort
            # prüfen (ungültiges Format wirft, bevor eine PDF geschrieben wird), separator als
            # Zeichenkette, map in eine case-sensitive Kopie (Ordinal) übertragen.
            if ($entry.Contains('dateFormat') -and $entry.Contains('map')) {
                throw "dateFormat and map cannot be combined in one mapping entry, field: '$field'"
            }

            if ($entry.Contains('dateFormat')) {
                $format = $entry['dateFormat']
                if (-not ($format -is [string]) -or $format -eq '') {
                    throw "mapping entry for field '$field': 'dateFormat' must be a non-empty string"
                }
                try {
                    # Probe: ein ungültiges Format wirft sofort, bevor eine PDF geschrieben wird.
                    [void](ConvertTo-DateString -Value ([datetime]'2026-01-01') -Format $format)
                }
                catch {
                    throw "invalid dateFormat for field '$field': $($_.Exception.Message)"
                }
                $spec['dateFormat'] = $format
            }

            if ($entry.Contains('separator')) {
                if (-not ($entry['separator'] -is [string])) {
                    throw "mapping entry for field '$field': 'separator' must be a string"
                }
                $spec['separator'] = [string]$entry['separator']
            }

            if ($entry.Contains('map')) {
                $mapValue = $entry['map']
                if (-not ($mapValue -is [System.Collections.IDictionary] -or $mapValue -is [pscustomobject])) {
                    throw "mapping entry for field '$field': 'map' must be an object"
                }
                # Case-sensitive (Ordinal): map ist strikt und zeichengenau.
                $mapTable = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
                if ($mapValue -is [pscustomobject]) {
                    foreach ($property in $mapValue.PSObject.Properties) { $mapTable[$property.Name] = $property.Value }
                }
                else {
                    foreach ($mapKey in $mapValue.Keys) { $mapTable[$mapKey] = $mapValue[$mapKey] }
                }
                $spec['map'] = $mapTable
            }
        }
        else {
            throw "mapping entry for field '$field' must be a string or an object"
        }

        # Reservierter Schlüssel _fileName: normal validiert, dann aus der Feldtabelle
        # heraus in den [ref]-Out-Parameter verschoben (ADR 0009).
        if ($field -eq '_fileName') {
            if ($null -eq $FileNameSpec) {
                throw "mapping uses the reserved key '_fileName' but no -FileNameSpec out parameter was provided"
            }
            $FileNameSpec.Value = $spec
        }
        else {
            $result[$field] = $spec
        }
    }

    return $result
}
