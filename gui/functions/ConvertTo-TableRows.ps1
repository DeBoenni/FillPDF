function ConvertTo-TableRows {
    <#
    .SYNOPSIS
        Schlüsselt Zeilenobjekte auf eine neue Spaltenmenge um (Spalte hinzufügen / umbenennen /
        löschen in der Datentabelle).

    .DESCRIPTION
        Liefert je Eingangszeile ein neues [pscustomobject] mit genau den übergebenen Spalten
        (in der Reihenfolge, Duplikate im Argument werden ignoriert). Werte gleichnamiger
        Eigenschaften werden übernommen, neue Spalten starten mit '', entfernte Spalten fallen
        weg. Mit -Rename (alt → neu) wird beim Umbenennen einer Spalte ihr Wert mitgenommen.

    .PARAMETER Columns
        Die neue Spaltenmenge.

    .PARAMETER Rows
        Die vorhandenen Zeilenobjekte (beliebige Objekte mit PSObject.Properties).

    .PARAMETER Rename
        Optionale Umsetzung alter Spaltennamen auf neue (alt → neu); Werte werden mitgenommen.

    .OUTPUTS
        object[] der umgeschlüsselten Zeilen.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Columns,

        [AllowEmptyCollection()]
        [object[]]$Rows = @(),

        [System.Collections.IDictionary]$Rename = @{}
    )

    $uniqueColumns = [string[]]@()
    $seen = @{}
    foreach ($c in $Columns) {
        if (-not $seen.ContainsKey($c)) { $seen[$c] = $true; $uniqueColumns += $c }
    }

    $result = @(foreach ($row in $Rows) {
        $hash = [ordered]@{}
        foreach ($c in $uniqueColumns) {
            $source = if ($Rename.Contains($c)) { [string]$Rename[$c] } else { $c }
            $value = ''
            if ($null -ne $row -and $null -ne $row.PSObject.Properties[$source]) { $value = $row.$source }
            $hash[$c] = $value
        }
        [pscustomobject]$hash
    })
    return $result
}
