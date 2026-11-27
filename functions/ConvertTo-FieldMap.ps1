function ConvertTo-FieldMap {
    <#
    .SYNOPSIS
        Übersetzt eine Datenzeile in eine Abbildung PDF-Feldname -> Feldwert.

    .DESCRIPTION
        Für jeden Eintrag in FieldToColumn (PDF-Feldname -> Spaltenname der Datendatei) wird
        der Wert der zugehörigen Spalte aus der Datenzeile gelesen und als Zeichenkette unter
        dem PDF-Feldnamen abgelegt. Fehlt eine gemappte Spalte in der Zeile, wird ein Fehler
        ausgelöst; null-Werte werden als leere Zeichenkette abgebildet. Spalten ohne
        Mapping-Eintrag werden ignoriert.

    .PARAMETER Row
        Datenzeile aus der Datendatei (z. B. von Import-SemicolonCsv oder Read-ExcelData).

    .PARAMETER FieldToColumn
        Abbildung PDF-Feldname -> Spaltenname der Datendatei.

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
