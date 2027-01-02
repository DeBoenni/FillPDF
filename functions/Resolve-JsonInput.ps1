# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Resolve-JsonInput {
    <#
    .SYNOPSIS
        Normalisiert einen Eingabeparameter, der Pfad, JSON-Zeichenkette oder Objekt sein kann.

    .DESCRIPTION
        Akzeptiert werden: ein Pfad zu einer JSON-Datei, eine rohe JSON-Zeichenkette oder
        ein direkt übergebenes Objekt (Hashtabelle, PSCustomObject, Array). Erkennungsreihenfolge:
        zuerst wird geprüft, ob die Zeichenkette ein vorhandener Pfad ist; dann, ob sie sich als
        JSON parsen lässt; ein Objekt wird unverändert durchgereicht. Eine Zeichenkette, die weder
        ein vorhandener Pfad noch gültiges JSON ist, löst einen sauberen Fehler aus, der weder den
        Inhalt der Zeichenkette noch Feldwerte nennt (siehe .vibe/references/security-checklist.md).

        JSON wird mit -AsHashtable geparst; ISO-Datumsstrings werden dabei wieder zu DateTime
        re-hydratisiert. $null wird als $null durchgereicht — die Pflichtprüfung obliegt dem Aufrufer.

    .PARAMETER InputObject
        Der zu normalisierende Wert (Pfad, JSON-Zeichenkette oder Objekt).

    .PARAMETER ParameterName
        Name des Parameters (z. B. 'Mapping') für saubere Fehlermeldungen.

    .OUTPUTS
        Das geparste Objekt bzw. das durchgereichte Objekt; $null bei $null-Eingabe.
    #>
    [CmdletBinding()]
    param(
        [object]$InputObject,
        [string]$ParameterName
    )

    if ($null -eq $InputObject) {
        return $null
    }

    if ($InputObject -is [string]) {

        # Erkennungsreihenfolge für Zeichenketten: 1) vorhandener Pfad -> JSON-Datei lesen,
        # 2) sonst als JSON-Zeichenkette parsen, 3) sonst sauberer Fehler (ohne Inhalt der
        # Zeichenkette, damit keine Dateiinhalte in Meldungen landen).
        if (Test-Path -LiteralPath $InputObject -PathType Leaf) {

            $path = (Resolve-Path -LiteralPath $InputObject).Path
            try {
                return ConvertFrom-Json -InputObject (Get-Content -LiteralPath $path -Raw) -AsHashtable
            }
            catch {
                # Die Parsermeldung wird verworfen: Sie kann Ausschnitte der Datei enthalten.
                throw "invalid JSON in file '$path' (parameter -$ParameterName)"
            }
        }

        try {
            return ConvertFrom-Json -InputObject $InputObject -AsHashtable
        }
        catch {
            # Weder vorhandener Pfad noch gültiges JSON: saubere Meldung ohne Inhalt der Zeichenkette.
            throw "-$ParameterName is neither an existing file nor valid JSON"
        }
    }

    return $InputObject
}
