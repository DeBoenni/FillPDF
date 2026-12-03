function ConvertTo-MappingJson {
    <#
    .SYNOPSIS
        Baut aus den Grid-Einträgen der GUI (einfache Feld → Spalte-Zuordnungen) und den
        erhaltenen erweiterten Specs den Text für das Mapping-JSON.

    .DESCRIPTION
        Einfache Einträge werden als String-Kurzform (Feld → Spalte) serialisiert; erweiterte
        Specs (Extended, Feldname → Rohwert) werden unverändert übernommen. kollidiert ein
        erweiterter Eintrag mit einem Grid-Eintrag (gleiches Feld), gewinnt das Grid — der
        erweiterte Eintrag fällt weg. Doppelte Feldnamen innerhalb von Simple sowie leere
        Feld- oder Spaltennamen werfen einen Fehler.

    .PARAMETER Simple
        Array von Objekten mit den Eigenschaften Field und Column (die Grid-Zeilen).

    .PARAMETER Extended
        Ordered dictionary / hashtable Feldname → Rohwert der erweiterten Specs.

    .OUTPUTS
        Der JSON-Text des Mappings (Objekt).
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Simple = @(),

        [System.Collections.IDictionary]$Extended = @{}
    )

    $map = [ordered]@{}
    foreach ($entry in $Simple) {
        $field = [string]$entry.Field
        $column = [string]$entry.Column
        if ([string]::IsNullOrWhiteSpace($field)) {
            throw 'ein Eintrag im Mapping-Grid hat keinen Feldnamen — Zeile löschen oder Feld wählen'
        }
        if ([string]::IsNullOrWhiteSpace($column)) {
            throw "dem Feld '$field' ist keine Spalte zugeordnet — Spalte wählen oder Zeile löschen"
        }
        if ($map.Contains($field)) {
            throw "das Feld '$field' kommt im Mapping-Grid doppelt vor"
        }
        $map[$field] = $column
    }
    foreach ($key in @($Extended.Keys)) {
        if (-not $map.Contains($key)) { $map[$key] = $Extended[$key] }
    }
    # leere Menge explizit als '{}' — ConvertTo-Json packt ein leeres IDictionary sonst in ein Array
    if ($map.Count -eq 0) { return '{}' }
    return ConvertTo-Json -InputObject $map -Depth 5
}
