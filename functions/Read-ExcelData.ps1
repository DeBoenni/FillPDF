function Read-ExcelData {
    <#
    .SYNOPSIS
        Liest eine Excel-Datei und gibt ihre Datenzeilen zurück.
    .DESCRIPTION
        Importiert die Excel-Datei über das PowerShell-Modul ImportExcel. Dabei
        wird das erste Arbeitsblatt gelesen. Fehlt die Datei, ist das Modul
        ImportExcel nicht verfügbar oder enthält das Arbeitsblatt keine
        Datenzeilen, wird ein Fehler ausgelöst.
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
    $rows = @(ImportExcel\Import-Excel -Path $resolvedPath)

    if ($rows.Count -eq 0) {
        throw "no data rows found in '$Path'"
    }

    return $rows
}
