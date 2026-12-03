function ConvertTo-TableRows {
    <#
    .SYNOPSIS
        Schlüsselt Zeilenobjekte auf eine neue Spaltenmenge um (Spalte hinzufügen / umbenennen /
        löschen in der Datentabelle).

    .DESCRIPTION
        Liefert je Eingangszeile ein neues [pscustomobject] mit genau den übergebenen Spalten
        (in der Reihenfolge, Duplikate im Argument werden ignoriert). Werte gleichnamiger
        Eigenschaften werden übernommen, neue Spalten starten mit '', entfernte Spalten fallen
        weg.

    .PARAMETER Columns
        Die neue Spaltenmenge.

    .PARAMETER Rows
        Die vorhandenen Zeilenobjekte (beliebige Objekte mit PSObject.Properties).

    .OUTPUTS
        object[] der umgeschlüsselten Zeilen.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Columns,

        [AllowEmptyCollection()]
        [object[]]$Rows = @()
    )

    $uniqueColumns = [string[]]@()
    $seen = @{}
    foreach ($c in $Columns) {
        if (-not $seen.ContainsKey($c)) { $seen[$c] = $true; $uniqueColumns += $c }
    }

    $result = @(foreach ($row in $Rows) {
        $hash = [ordered]@{}
        foreach ($c in $uniqueColumns) {
            $value = ''
            if ($null -ne $row -and $null -ne $row.PSObject.Properties[$c]) { $value = $row.$c }
            $hash[$c] = $value
        }
        [pscustomobject]$hash
    })
    return $result
}
