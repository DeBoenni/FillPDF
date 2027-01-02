# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function ConvertTo-DateString {
    <#
    .SYNOPSIS
        Wandelt einen Wert in eine Zeichenkette um; datumstypisierte Werte optional mit Format.

    .DESCRIPTION
        null wird als leere Zeichenkette abgebildet. DateTime- und DateTimeOffset-Werte
        (z. B. Zellenwerte aus XLSX-Dateien) werden mit dem angegebenen .NET-Datumsformat
        in invarianter Kultur formatiert, sofern Format nicht leer ist; bei leerem Format
        bleibt die bisherige [string]-Konvertierung. Alle anderen Werte — insbesondere
        Zeichenketten aus CSV-Dateien — werden unverändert mit [string] konvertiert.

        Wird im erweiterten Mapping als pro-Feld-dateFormat verwendet (siehe
        functions/Resolve-Mapping.ps1 und docs/adr/0007-extended-mapping-schema.md).

        Ein ungültiges Format löst einen Fehler aus, der nur den Formatstring nennt,
        niemals Feldwerte (siehe .vibe/references/security-checklist.md).

    .PARAMETER Value
        Der umzuwandelnde Wert.

    .PARAMETER Format
        .NET-Datums-/Zeitformatzeichenkette (z. B. 'dd.MM.yyyy'), die auf DateTime- und
        DateTimeOffset-Werte mit invarianter Kultur angewendet wird.
        Standard: leer = bisherige [string]-Konvertierung.

    .OUTPUTS
        Zeichenkette.
    #>
    [CmdletBinding()]
    param(
        [object]$Value,
        [string]$Format = ''
    )

    if ($null -eq $Value) {
        return ''
    }

    if ($Format -and ($Value -is [datetime] -or $Value -is [datetimeoffset])) {
        try {
            return $Value.ToString($Format, [System.Globalization.CultureInfo]::InvariantCulture)
        }
        catch {
            # Nur der ToString-Aufruf steht im try-Block: Jede Ausnahme hier ist ein
            # ungültiges Format. Die Meldung nennt nur den Formatstring, nie den Wert.
            throw "invalid dateFormat '$Format': not a valid .NET date/time format string"
        }
    }

    return [string]$Value
}
