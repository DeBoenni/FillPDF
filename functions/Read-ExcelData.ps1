# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Read-ExcelData {
    <#
    .SYNOPSIS
        Liest eine Excel-Datei und gibt ihre Datenzeilen zurück.
    .DESCRIPTION
        Importiert die Excel-Datei über das PowerShell-Modul ImportExcel. Dabei
        wird das erste Arbeitsblatt gelesen. Fehlt die Datei, ist das Modul
        ImportExcel nicht verfügbar oder enthält das Arbeitsblatt keine
        Datenzeilen, wird ein Fehler ausgelöst. Der Pfad wird literal behandelt:
        Wildcard-Zeichen ('[', ']', '*', '?') im Dateinamen werden nicht ausgewertet.
    .PARAMETER Path
        Pfad zur Excel-Datei.
    .OUTPUTS
        Array mit einem Objekt je Datenzeile (Spalte = Eigenschaft).
    #>
    [CmdletBinding()]
    param(
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "file not found: '$Path'"
    }

    if (-not (Get-Module -ListAvailable -Name ImportExcel)) {
        throw "required PowerShell module 'ImportExcel' not found"
    }

    $resolvedPath = (Resolve-Path -LiteralPath $Path).Path

    # Import-Excel hat kein -LiteralPath; sein -Path ist wildcard-fähig (es ruft
    # intern Resolve-Path auf), sodass ein Dateiname mit '[', ']' oder '*' nicht
    # gefunden oder stillschweigend eine andere Datei liefern würde. Das Paket
    # wird daher über einen literalen .NET-Stream geöffnet und per -ExcelPackage
    # übergeben (erstes Arbeitsblatt wie gehabt).
    Import-Module -Name ImportExcel
    $stream = [System.IO.File]::Open(
        $resolvedPath,
        [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Read,
        [System.IO.FileShare]::ReadWrite
    )
    $package = [OfficeOpenXml.ExcelPackage]::new($stream)

    try {
        $rows = @(ImportExcel\Import-Excel -ExcelPackage $package)
    }
    finally {
        $package.Dispose()
        $stream.Dispose()
    }

    if ($rows.Count -eq 0) {
        throw "no data rows found in '$Path'"
    }

    return $rows
}
