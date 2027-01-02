# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Import-SemicolonCsv {
    <#
    .SYNOPSIS
        Liest eine semikolongetrennte CSV-Datei und gibt ihre Datenzeilen zurück.

    .DESCRIPTION
        Öffnet die CSV-Datei in der angegebenen Codierung und übergibt den gesamten
        Dateiinhalt an ConvertFrom-Csv (Trennzeichen Semikolon).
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

    # Windows Encoding-Provider muss Encoding der csv-Datei unterstützen können
    # Hintergrund: bestimmte alte Encodings können nicht zum standardmäßigen Encoding-Satz unter Powershell 7
    [System.Text.Encoding]::RegisterProvider(
        [System.Text.CodePagesEncodingProvider]::Instance
    )

    try {
        $encoding = [System.Text.Encoding]::GetEncoding($EncodingName)
    }
    catch {
        throw "Unsupported encoding '$EncodingName'."
    }

    # gesamte Datei einlesen
    $content = [System.IO.File]::ReadAllText($Path, $encoding)

    if ([string]::IsNullOrWhiteSpace($content)) {
        throw "no data found in '$Path'"
    }

    # Daten mit ConvertFrom-Csv interpretieren und in ein Array schreiben
    $rows = @($content | ConvertFrom-Csv -Delimiter ';')

    if ($rows.Count -eq 0) {
        throw "no data rows found in '$Path'"
    }
    return $rows
}
