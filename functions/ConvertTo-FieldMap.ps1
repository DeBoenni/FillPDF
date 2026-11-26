function ConvertTo-FieldMap {
    <#
    .SYNOPSIS
        Übersetzt eine CSV-Datenzeile in eine Abbildung PDF-Feldname -> Feldwert.

    .DESCRIPTION
        Für jeden Eintrag in FieldToColumn (PDF-Feldname -> CSV-Spaltenname) wird der Wert
        der zugehörigen Spalte aus der Datenzeile gelesen und als Zeichenkette unter dem
        PDF-Feldnamen abgelegt. Fehlt eine gemappte Spalte in der Zeile, wird ein Fehler
        ausgelöst; null-Werte werden als leere Zeichenkette abgebildet. CSV-Spalten ohne
        Mapping-Eintrag werden ignoriert (gleiche Richtung wie das geplante mapping.json:
        PDF-Feldname -> CSV-Spaltenname).

    .PARAMETER Row
        Datenzeile aus der CSV (z. B. von Import-SemicolonCsv / ConvertFrom-Csv).

    .PARAMETER FieldToColumn
        Abbildung PDF-Feldname -> CSV-Spaltenname.

    .OUTPUTS
        [ordered] Hashtabelle: PDF-Feldname -> Feldwert als Zeichenkette.
    #>
    [CmdletBinding()]
    param(
        [pscustomobject]$Row,
        [System.Collections.IDictionary]$FieldToColumn
    )

    $map = [ordered]@{}
    foreach ($field in $FieldToColumn.Keys) {
        $columnName = [string]$FieldToColumn[$field]
        $columnProperty = $Row.PSObject.Properties[$columnName]

        if ($null -eq $columnProperty) {
            throw "mapped columnName '$columnName' (for field '$field') not found in data row"
        }

        if ($null -eq $columnProperty.Value) { 
            $map[$field] = ''
        }
        else {
            $map[$field] = [string]$columnProperty.Value
        }
    }
    return $map
}
