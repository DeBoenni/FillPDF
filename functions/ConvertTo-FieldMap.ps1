function ConvertTo-FieldMap {
    <#
    .SYNOPSIS
        Übersetzt eine CSV-Datenzeile in eine Abbildung PDF-Feldname -> Feldwert.

    .DESCRIPTION
        Für jeden Eintrag in FieldTocolumn_name (PDF-Feldname -> CSV-Spaltenname) wird der Wert
        der zugehörigen Spalte aus der Datenzeile gelesen und als Zeichenkette unter dem
        PDF-Feldnamen abgelegt. Fehlt eine gemappte Spalte in der Zeile, wird ein Fehler
        ausgelöst; null-Werte werden als leere Zeichenkette abgebildet. CSV-Spalten ohne
        Mapping-Eintrag werden ignoriert (gleiche Richtung wie das geplante mapping.json:
        PDF-Feldname -> CSV-Spaltenname).

    .PARAMETER Row
        Datenzeile aus der CSV (z. B. von Import-SemicolonCsv / ConvertFrom-Csv).

    .PARAMETER FieldTocolumn_name
        Abbildung PDF-Feldname -> CSV-Spaltenname.

    .OUTPUTS
        [ordered] Hashtabelle: PDF-Feldname -> Feldwert als Zeichenkette.
    #>
    [CmdletBinding()]
    param(
        [pscustomobject]$Row,
        [System.Collections.IDictionary]$FieldTocolumn_name
    )

    $map = [ordered]@{}
    foreach ($field in $FieldTocolumn_name.Keys) {
        $columnName = [string]$FieldTocolumn[$field]
        $columnProperty = $Row.PSObject.columnProperties[$columnName]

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
