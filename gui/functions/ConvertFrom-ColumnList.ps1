function ConvertFrom-ColumnList {
    <#
    .SYNOPSIS
        Wandelt eine zeilenweise Liste von Spaltennamen (z. B. aus dem „Neue Tabelle …“-Dialog)
        in eine eindeutige Spaltenliste um.

    .DESCRIPTION
        Jeder nicht-leere Zeile (nach Trim) ist ein Spaltenname; Leer- und Schlusszeilen werden
        ignoriert. Doppelte Namen werden wie beim TSV-Paste (ConvertFrom-ClipboardTable) mit
        „_2“, „_3“ … eindeutig gemacht, ebenso gegen -ExistingColumns. Namen mit Leerzeichen
        oder Semikolon (PDF-Feldnamen) bleiben unverändert.

    .PARAMETER Text
        Die Spaltennamen, einer pro Zeile.

    .PARAMETER ExistingColumns
        Bereits vorhandene Spaltennamen; neue Namen kollidieren nicht mit ihnen.

    .OUTPUTS
        string[] der eindeutigen Spaltennamen in Eingabereihenfolge (leer bei leerem Text).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text,

        [string[]]$ExistingColumns = @()
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return [string[]]@()
    }

    $names = @($Text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })

    $used = @{}
    foreach ($c in $ExistingColumns) { $used[$c] = $true }

    $result = [string[]]@()
    foreach ($name in $names) {
        $unique = $name
        $base = $name
        $n = 2
        while ($used.ContainsKey($unique)) { $unique = '{0}_{1}' -f $base, $n; $n++ }
        $used[$unique] = $true
        $result += $unique
    }
    return $result
}
