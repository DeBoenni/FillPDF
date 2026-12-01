function ConvertTo-FieldMap {
    <#
    .SYNOPSIS
        Übersetzt eine Datenzeile in eine Abbildung PDF-Feldname -> Feldwert.

    .DESCRIPTION
        Für jeden Eintrag in FieldToColumn (PDF-Feldname -> Eintrag) wird der Feldwert über
        die pro-Eintrag-Quelle aufgelöst und als Zeichenkette unter dem PDF-Feldnamen abgelegt.

        Ein Eintrag ist entweder eine Zeichenkette (Spaltenname der Datendatei — Kurzform,
        rückwärtskompatibel) oder ein Objekt mit genau einem Quellschlüssel:

        - column:   Wert der Spalte aus der Datenzeile
        - variable: Wert aus -Variables (pro Lauf, nicht pro Zeile)
        - env:      Prozess-Umgebungsvariable
        - value:    Literalwert aus dem Mapping
        - concat:   Array von Teilen (Zeichenkette = Spalten-Kurzform, Objekt = eigene Quelle);
                    die Teile werden mit separator (Standard: ein Leerzeichen) verbunden

        Modifikatoren: dateFormat (invariante Kultur, nur auf DateTime/DateTimeOffset-Werte —
        Zeichenketten aus CSV bleiben unverändert), map (strikte, case-sensitiv exakte
        Übersetzung des aufgelösten Werts, z. B. { ja = "/Yes" }).

        Ablauf pro Eintrag: Teile auflösen -> null wird zu '' -> datumstypisierte Teile mit
        dateFormat formatieren, alles andere mit [string] -> Teile mit separator verbinden ->
        bei map strikte Suche des verbundenen Werts (Treffer oder Fehler). Fehlt eine
        gemappte Spalte/Variable/Umgebungsvariable oder hat der aufgelöste Wert keinen
        map-Eintrag, wird ein Fehler ausgelöst, der nur die Referenz (Spalten-/Variablen-/
        Feldname), niemals den Wert nennt. Spalten ohne Mapping-Eintrag werden ignoriert.

        Setzt voraus, dass functions/ConvertTo-DateString.ps1 geladen ist.

    .PARAMETER Row
        Datenzeile aus der Datendatei (z. B. von Import-SemicolonCsv oder Read-ExcelData).

    .PARAMETER FieldToColumn
        Abbildung PDF-Feldname -> Eintrag (Zeichenkette = Spaltenname oder Objekt-Spezifikation;
        z. B. von Resolve-Mapping).

    .PARAMETER Variables
        Optionale pro-Lauf-Werte (Hashtabelle), die Einträge mit der Quelle 'variable' auflösen.

    .OUTPUTS
        [ordered] Hashtabelle: PDF-Feldname -> einzutragener Feldwert als Zeichenkette.
    #>
    [CmdletBinding()]
    param(
        [pscustomobject]$Row,
        [System.Collections.IDictionary]$FieldToColumn,
        [System.Collections.IDictionary]$Variables = $null
    )

    $sourceKeys = @('column', 'variable', 'env', 'value', 'concat')

    # Löst eine einzelne Quelle (ohne concat) zu einem Rohwert auf.
    function Resolve-SourceValue {

        param(
            [string]$SourceKey,
            [object]$SourceValue,
            [string]$Field
        )

        switch ($SourceKey) {

            'column' {
                $columnName = [string]$SourceValue
                $columnProperty = $Row.PSObject.Properties[$columnName]
                if ($null -eq $columnProperty) {
                    throw "mapped columnName '$columnName' (for field '$Field') not found in data row"
                }
                return $columnProperty.Value
            }

            'variable' {
                $variableName = [string]$SourceValue
                if ($null -eq $Variables -or -not $Variables.Contains($variableName)) {
                    throw "variable '$variableName' (for field '$Field') not found in -Variables"
                }
                return $Variables[$variableName]
            }

            'env' {
                $envName = [string]$SourceValue
                $envValue = [Environment]::GetEnvironmentVariable($envName)
                if ($null -eq $envValue) {
                    throw "environment variable '$envName' (for field '$Field') is not set"
                }
                return $envValue
            }

            'value' {
                return $SourceValue
            }
        }
    }

    $map = [ordered]@{}
    foreach ($field in $FieldToColumn.Keys) {

        $entry = $FieldToColumn[$field]

        # Schritt 1: Eintrag normalisieren — eine Zeichenkette ist die Spalten-Kurzform
        # (rückwärtskompatibel), ein PSCustomObject wird zur Schlüssel-Wert-Tabelle.
        if ($entry -is [string]) {
            $entry = @{ column = $entry }
        }
        elseif ($entry -is [pscustomobject]) {
            $entryTable = @{}
            foreach ($property in $entry.PSObject.Properties) { $entryTable[$property.Name] = $property.Value }
            $entry = $entryTable
        }

        # Schritt 2: Quelle bestimmen — genau ein Quellschlüssel pro Eintrag.
        $entryKeys = @($entry.Keys)
        $present = @($entryKeys | Where-Object { $sourceKeys -contains $_ })
        if ($present.Count -ne 1) {
            throw "mapping entry must contain exactly one source key (column, variable, env, value, concat), field: '$field'"
        }
        $sourceKey = $present[0]

        # Schritt 3: Rohwerte der Teile auflösen (column/variable/env/value; concat elementweise).
        $rawParts = @()
        if ($sourceKey -eq 'concat') {
            foreach ($element in @($entry['concat'])) {
                if ($element -is [string]) {
                    $rawParts += Resolve-SourceValue -SourceKey 'column' -SourceValue $element -Field $field
                }
                else {
                    if ($element -is [pscustomobject]) {
                        $elementTable = @{}
                        foreach ($property in $element.PSObject.Properties) {
                            $elementTable[$property.Name] = $property.Value
                        }
                        $element = $elementTable
                    }
                    $elementSources = @(@($element.Keys) | Where-Object { $sourceKeys -contains $_ })
                    if ($elementSources.Count -ne 1 -or $elementSources[0] -eq 'concat') {
                        throw "concat element must contain exactly one source key (column, variable, env, value), field: '$field'"
                    }
                    $rawParts += Resolve-SourceValue -SourceKey $elementSources[0] -SourceValue $element[$elementSources[0]] -Field $field
                }
            }
        }
        else {
            $rawParts = @(Resolve-SourceValue -SourceKey $sourceKey -SourceValue $entry[$sourceKey] -Field $field)
        }

        # Schritt 4: Teile in Zeichenketten umwandeln — null wird zu '', datumstypisierte Teile
        # mit dateFormat (invariante Kultur), alles andere mit [string] (CSV-Zeichenketten bleiben unverändert).
        $dateFormat = ''
        if ($entry.Contains('dateFormat')) {
            $dateFormat = [string]$entry['dateFormat']
        }
        $stringParts = foreach ($part in $rawParts) {
            ConvertTo-DateString -Value $part -Format $dateFormat
        }

        # Schritt 5: Teile mit separator verbinden (Standard: ein Leerzeichen).
        $separator = ' '
        if ($entry.Contains('separator')) {
            $separator = [string]$entry['separator']
        }
        $joined = [string]::Join($separator, @($stringParts))

        # Schritt 6: bei map strikte, case-sensitiv exakte Übersetzung des verbundenen Werts;
        # ein fehlender Eintrag ist ein Fehler, dessen Meldung nur die Referenz nennt.
        if ($entry.Contains('map')) {
            # Strikte, case-sensitiv exakte Suche — ohne den aufgelösten Wert zu melden.
            $mapTable = $entry['map']
            $mapped = $null
            $found = $false
            foreach ($mapKey in @($mapTable.Keys)) {
                if ([string]$mapKey -ceq $joined) {
                    $mapped = $mapTable[$mapKey]
                    $found = $true
                    break
                }
            }
            if (-not $found) {
                $sourceDescription = if ($sourceKey -eq 'concat') { 'concat' } else { "$sourceKey '$($entry[$sourceKey])'" }
                throw "field '$field': no map entry for the resolved value (source: $sourceDescription)"
            }
            $map[$field] = [string]$mapped
        }
        else {
            $map[$field] = $joined
        }
    }
    return $map
}
