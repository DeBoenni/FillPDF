function Import-SemicolonCsv {
    <#
    .SYNOPSIS
        Liest eine semikolongetrennte CSV-Datei und gibt ihre Datenzeilen zurück.

    .DESCRIPTION
        Öffnet die CSV-Datei in der angegebenen Codierung und übergibt alle
        nicht leeren Zeilen an ConvertFrom-Csv (Trennzeichen Semikolon).
        Fehlt die Datei oder enthält sie keine Datenzeilen, wird ein Fehler
        ausgelöst. Bei Bedarf wird der CodePagesEncodingProvider registriert,
        damit neben Unicode auch Codierungen wie windows-1252 nutzbar sind.

    .PARAMETER Path
        Pfad zur CSV-Datei.

    .PARAMETER EncodingName
        Name der Codierung (z. B. 'utf-8', 'windows-1252'). Standard: 'utf-8'.

    .OUTPUTS
        Array mit einem Objekt je Datenzeile (Spalte = Eigenschaft).
    #>
    [CmdletBinding()]
    param(
        [string]$Path,
        [string]$EncodingName = 'utf-8'
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "file not found: '$Path'"
    }
    try {
        [void][System.Text.Encoding]::GetEncoding(1252)
    }
    catch {
        [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)
    }
    $encoding = [System.Text.Encoding]::GetEncoding($EncodingName)
    $lines = [System.IO.File]::ReadAllLines($Path, $encoding)
    $rows = @($lines | Where-Object { $_ -and $_.Trim() } | ConvertFrom-Csv -Delimiter ';')
    if ($rows.Count -eq 0) {
        throw "no data rows found in '$Path'"
    }
    return $rows
}
