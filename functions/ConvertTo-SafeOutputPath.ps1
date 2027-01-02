# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function ConvertTo-SafeOutputPath {
    <#
    .SYNOPSIS
        Macht aus einem aufgelösten (nicht vertrauenswürdigen) Namen einen sicheren,
        einzelnen Ausgabepfad unterhalb eines Ausgabeverzeichnisses.

    .DESCRIPTION
        Der Name stammt aus Datenzellen (CSV/XLSX) oder dem Mapping und ist damit
        nicht vertrauenswürdig (siehe .vibe/references/security-checklist.md). Die
        Funktion wendet, in dieser Reihenfolge, an:

        1. Sanitizing auf ein einziges Pfadsegment: Führende/nachfolgende Leerzeichen
           und Punkte werden abgeschnitten; beim Zerlegen an / und \ wird ein Segment,
           das genau .. ist, zu _ ; jedes Zeichen aus der festen Windows-Menge
           ungueltiger Dateinamen-Zeichen (Steuerzeichen 0-31 sowie : \ / * ? " < > |)
           wird zu _ ersetzt — bewusst nicht [System.IO.Path]::GetInvalidFileNameChars(),
           das plattformabhaengig ist (unter Linux nur \0 und /), damit auf jedem OS
           dieselben Namen entstehen und z. B. unter Linux erzeugte Ausgaben auch auf
           Windows sicher sind.
        2. Reservierte Windows-Gerätenamen (CON, PRN, AUX, NUL, COM1-9, LPT1-9 — auch
           mit Endung, z. B. CON.pdf) erhalten ein angehängtes _.
        3. Leeres Ergebnis (z. B. nur .. oder nur Punkte/Leerzeichen) -> Fehler.
        4. Längenbegrenzung: mehr als 200 Zeichen im Namensteil -> Fehler (kein
           Abschneiden, das Kollisionen riskieren würde).
        5. Endungs-Normalisierung: eine nachgestellte Endung .pdf (egal welche
           Groß-/Kleinschreibung) wird entfernt, dann wird immer .pdf angehängt —
           nie eine doppelte Endung.
        6. Containment (Defense in Depth, z. B. gegen NTFS-Alternate-Data-Streams): Der
           Name wird unter -OutputRoot joined, der Pfad absolut gemacht und per
           GetRelativePath geprüft, dass er im Ausgabeverzeichnis bleibt; ein Pfad, der
           hinauszeigt, wird abgelehnt.

        Fehlermeldungen sind statisch und nennen niemals den aufgelösten Namen (der
        Zellwerte/PII enthalten kann); der Aufrufer ergänzt bei Bedarf die Zeilennummer.

    .PARAMETER OutputRoot
        Bereits aufgelöster (absoluter) Pfad des Ausgabeverzeichnisses.

    .PARAMETER Name
        Der aufgelöste Dateiname (ohne Pfad) — darf eine .pdf-Endung enthalten.

    .OUTPUTS
        Zeichenkette: absoluter Pfad der Ausgabedatei direkt unterhalb von -OutputRoot,
        immer mit der Endung .pdf.
    #>
    [CmdletBinding()]
    param(
        [string]$OutputRoot,
        [string]$Name
    )

    $rootFull = [System.IO.Path]::GetFullPath($OutputRoot)

    # Schritt 1: Leerzeichen und Punkte an den Rändern des Rohnamens abschneiden.
    $trimmed = ([string]$Name).Trim().Trim('.').Trim()
    if ($trimmed -eq '') {
        throw 'output file name resolves to an empty name'
    }

    # Schritt 2: In Segmente zerlegen; '..'-Segmente und ungültige Zeichen -> '_'.
    # Feste, plattformunabhängige Menge statt [System.IO.Path]::GetInvalidFileNameChars()
    # (das ist unter Linux nur "\0" und "/" und liesse z. B. ':' stehen): Steuerzeichen
    # 0-31 sowie die Windows-Sonderzeichen " < > | : * ? \ /.
    $invalidChars = [char[]](0..31 | ForEach-Object { [char]$_ }) + [char[]]'"<>|:*?/\'
    $segments = $trimmed -split '[\\/]'
    $cleanSegments = foreach ($segment in $segments) {
        if ($segment -eq '..') {
            '_'
        }
        else {
            $chars = $segment.ToCharArray()
            for ($i = 0; $i -lt $chars.Count; $i++) {
                if ($invalidChars -contains $chars[$i]) { $chars[$i] = '_' }
            }
            -join $chars
        }
    }
    $name = ($cleanSegments -join '_').Trim().Trim('.').Trim()
    if ($name -eq '') {
        throw 'output file name resolves to an empty name'
    }

    # Schritt 3: Reservierte Windows-Gerätenamen entschärfen (auch mit Endung).
    if ($name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
        $name = $name -replace '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])', '$1_'
    }

    # Schritt 4: Längenbegrenzung des Namensteils (ohne Endung).
    if ($name.Length -gt 200) {
        throw 'output file name exceeds 200 characters'
    }

    # Schritt 5: Endung normalisieren — nachgestelltes .pdf (case-insensitiv) entfernen,
    # dann immer genau einmal .pdf anhängen.
    if ($name -match '\.pdf$') {
        $name = $name.Substring(0, $name.Length - 4).Trim().Trim('.').Trim()
        if ($name -eq '') {
            throw 'output file name resolves to an empty name'
        }
    }
    $name = $name + '.pdf'

    # Schritt 6: Unter das Ausgabeverzeichnis joinen, absolut machen und per
    # GetRelativePath verifizieren, dass der Pfad im Ausgabeverzeichnis bleibt.
    $candidate = [System.IO.Path]::GetFullPath((Join-Path $rootFull $name), $rootFull)
    $relative = [System.IO.Path]::GetRelativePath($rootFull, $candidate)
    if ($relative.StartsWith('..') -or [System.IO.Path]::IsPathRooted($relative)) {
        throw 'output file name would escape the output directory'
    }

    return $candidate
}
