function ConvertTo-JsonArgument {
    <#
    .SYNOPSIS
        Serialisiert einen Objekt-Parameter für die Weitergabe an den isolierten Kindprozess.

    .DESCRIPTION
        Die Prozessisolation (ADR 0004) kann nur Zeichenketten auf der Kommandozeile übergeben.
        Objekt-Parameter (-Data, -Mapping, -Variables als Hashtabelle/Objekt) werden deshalb zu
        JSON serialisiert und als Parameterwert inline übergeben. Ist die serialisierte Form zu
        lang für die Kommandozeile (ca. 32k Zeichen), wird sie stattdessen in eine temporäre
        JSON-Datei geschrieben; der Pfad landet in der Umgebungsvariable FILLPDF_JSON_<NAME>, die
        der Kindprozess wieder einliest und löscht. Die Isolation wird dadurch nie übersprungen.

        DateTime-Werte überstehen die JSON-Runde (ConvertTo-Json → ISO-Zeichenkette →
        ConvertFrom-Json re-hydratisiert DateTime), sodass pro-Feld-dateFormat auch über den
        Kindprozess hinweg funktioniert.

    .PARAMETER Name
        Name des Parameters (z. B. 'Data'); bestimmt den Namen der Umgebungsvariable
        (FILLPDF_JSON_DATA) beim Auslagern in eine Datei.

    .PARAMETER Value
        Der zu serialisierende Objekt-Wert.

    .PARAMETER MaxInlineLength
        Maximale Länge der inline übergebenen JSON-Zeichenkette. Darüber wird in eine
        temporäre Datei ausgelagert. Standard: 30000 (unter dem ~32k-Limit der Kommandozeile).

    .OUTPUTS
        Objekt mit den Eigenschaften Text (inline zu übergebende JSON-Zeichenkette oder $null
        bei Auslagerung), SpillFile (Pfad der temporären Datei oder $null) und EnvVar (Name der
        gesetzten Umgebungsvariable oder $null).
    #>
    [CmdletBinding()]
    param(
        [string]$Name,
        [object]$Value,
        [int]$MaxInlineLength = 30000
    )

    # Schritt 1: Objekt kompakt serialisieren (Depth 100 für beliebig tiefe Zeilenobjekte).
    $json = ConvertTo-Json -InputObject $Value -Compress -Depth 100

    # Schritt 2: passt unter das Limit -> inline als Parameterwert an den Kindprozess.
    if ($json.Length -le $MaxInlineLength) {
        return [pscustomobject]@{ Text = $json; SpillFile = $null; EnvVar = $null }
    }

    # Schritt 3: zu lang für die Kommandozeile -> Payload in eine temporäre Datei im
    # System-Temp (zufälliger Name) auslagern; nur der Pfad geht über die Umgebung an den
    # Kindprozess (keine Werte in der Kommandozeile, Datei wird nach dem Lauf gelöscht).
    $tempPath = Join-Path ([System.IO.Path]::GetTempPath()) ('fillpdf-payload-' + [guid]::NewGuid().ToString('N') + '.json')
    Set-Content -LiteralPath $tempPath -Value $json -Encoding utf8
    $resolved = (Resolve-Path -LiteralPath $tempPath).Path
    $envVar = 'FILLPDF_JSON_' + $Name.ToUpperInvariant()
    [Environment]::SetEnvironmentVariable($envVar, $resolved)
    return [pscustomobject]@{ Text = $null; SpillFile = $resolved; EnvVar = $envVar }
}
