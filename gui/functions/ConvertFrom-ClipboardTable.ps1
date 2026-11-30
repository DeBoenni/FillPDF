function ConvertFrom-ClipboardTable {
    <#
    .SYNOPSIS
        Wandelt TSV-Text aus der Zwischenablage (z. B. aus Excel kopiert) in Spaltennamen
        und Datenzeilen um.

    .DESCRIPTION
        Die erste Zeile des Textes ist die Kopfzeile (Spaltennamen), jede weitere Zeile
        eine Datenzeile; Zellen werden an Tabulatoren getrennt. Leere Schlusszeilen werden
        ignoriert, leere oder doppelte Spaltennamen durch "Spalte_N" ersetzt und fehlende
        Zellen mit leeren Zeichenketten aufgefüllt. In Zellen eingebettete Zeilenumbrüche
        werden nicht unterstützt (Grenze des PoC).

    .PARAMETER Text
        Der TSV-Text aus der Zwischenablage.

    .OUTPUTS
        Objekt mit Columns (string[]) und Rows (Array von [pscustomobject], eine
        Eigenschaft je Spalte).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return [pscustomobject]@{ Columns = [string[]]@(); Rows = @() }
    }

    $lines = @($Text -split "`r?`n")
    while ($lines.Count -gt 1 -and $lines[$lines.Count - 1] -eq '') {
        $lines = $lines[0..($lines.Count - 2)]
    }
    if ($lines.Count -eq 1 -and $lines[0] -eq '') { $lines = @() }
    if ($lines.Count -eq 0) {
        return [pscustomobject]@{ Columns = [string[]]@(); Rows = @() }
    }

    $columns = @($lines[0] -split "`t", -1)
    $used = @{}
    for ($i = 0; $i -lt $columns.Count; $i++) {
        $name = $columns[$i]
        if ([string]::IsNullOrWhiteSpace($name)) { $name = 'Spalte_{0}' -f ($i + 1) }
        $base = $name
        $n = 2
        while ($used.ContainsKey($name)) { $name = '{0}_{1}' -f $base, $n; $n++ }
        $used[$name] = $true
        $columns[$i] = $name
    }

    $dataLines = @()
    if ($lines.Count -gt 1) { $dataLines = @($lines[1..($lines.Count - 1)]) }

    $rows = @(foreach ($line in $dataLines) {
        $cells = @($line -split "`t", -1)
        $hash = [ordered]@{}
        for ($i = 0; $i -lt $columns.Count; $i++) {
            $hash[$columns[$i]] = if ($i -lt $cells.Count) { $cells[$i] } else { '' }
        }
        [pscustomobject]$hash
    })

    return [pscustomobject]@{ Columns = [string[]]$columns; Rows = $rows }
}
