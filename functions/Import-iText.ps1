# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Import-iText {
    <#
    .SYNOPSIS
        Lädt iText und dessen NuGet-Abhängigkeiten aus lib\ in den aktuellen Runspace.

    .DESCRIPTION
        Einmalig aus dem Haupt-Skript aufrufen (FillPdf.ps1 dot-sourced diese Datei und
        ruft danach Import-iText auf). Assemblies werden prozessweit mit
        [Reflection.Assembly]::LoadFrom geladen und bleiben dadurch auch nach Rückkehr
        der Funktion im Haupt-Runspace verfügbar.

        Die itext.*-Assemblies werden explizit geladen (itext.commons zuerst). Jede andere
        Abhängigkeit, die die .NET-Laufzeit nicht selbst auflösen kann (z. B. die
        NuGet-Pakete unter lib\), wird von einem Fallback-AssemblyResolve-Handler geliefert.
        Der Handler löst dabei nur Abhängigkeiten von Assemblies auf, die selbst aus dem
        über -LibPath validierten Stammordner geladen wurden, und nur DLL-Pfade unterhalb
        dieses Ordners (CWE-427). Mehrfaches Aufrufen ist unbedenklich.

    .PARAMETER LibPath
        Stammordner mit den entpackten NuGet-Paketen. Standardwert: <repo>\lib.
        Der Pfad wird wörtlich (-LiteralPath) interpretiert; Wildcard-Zeichen werden
        nicht ausgewertet.

    .OUTPUTS
        Die einfachen Namen der geladenen iText-Assemblies.
    #>
    [CmdletBinding()]
    param(
        [string]$LibPath
    )

    if (-not $LibPath) { 
        $LibPath = Join-Path $PSScriptRoot '..' 'lib' 
    }
    # -LiteralPath: -LibPath ist ein Aufrufer-Parameter (Trust Boundary, siehe
    # .vibe/references/security-checklist.md) und darf keine Wildcard-Auswertung
    # erfahren (CWE-427) - sonst wuerde ein Pfad mit '[', '*' oder ']' zu einem anderen
    # Verzeichnis aufloesen als der Literalstring.
    if (-not (Test-Path -LiteralPath $LibPath -PathType Container)) {
        throw "iText library folder not found: '$LibPath'. Restore the NuGet packages into lib\ first."
    }
    $libRoot = (Resolve-Path -LiteralPath $LibPath).Path
    $runtime = [Environment]::Version

    # Bewertet einen TFM-Ordnername (TFM = Target Framework Moniker, Zielplattform-Bezeichner),
    # damit jedes Paket den besten Ordner nutzt, den die aktuelle Laufzeit laden kann:
    # höchstes netX.Y <= Laufzeitversion, dann höchstes netstandard, dann net4x als letzter Ausweg.
    $scoreTfm = {
        param([string]$name)
        if ($name -match '^net(\d+)\.(\d+)$') {
            $v = [version]"$($Matches[1]).$($Matches[2])"
            if ($v -le $runtime) { return 10000 + $v.Major * 100 + $v.Minor }
            return -1
        }
        if ($name -match '^netstandard(\d+)\.(\d+)$') { 
            return 5000 + [int]$Matches[1] * 100 + [int]$Matches[2] 
        }
        if ($name -match '^net(\d{2,3})$') { 
            return 100 + [int]$Matches[1] 
        }
        return -1
    }

    # Abbildung Assembly-Dateiname (klein geschrieben) -> DLL-Pfad (DLL = Dynamic Link Library,
    # dynamische Programmbibliothek); pro Paket gewinnt der beste TFM-Ordner.
    $map = @{}
    foreach ($pkg in Get-ChildItem -LiteralPath $libRoot -Directory) {
        $pkgLib = Join-Path $pkg.FullName 'lib'
        if (-not (Test-Path -LiteralPath $pkgLib -PathType Container)) {
            continue
        }
        $best = Get-ChildItem -LiteralPath $pkgLib -Directory |
            ForEach-Object { [pscustomobject]@{ Dir = $_.FullName; Score = (& $scoreTfm $_.Name) } } |
            Where-Object { $_.Score -ge 0 } |
            Sort-Object Score -Descending |
            Select-Object -First 1
        if (-not $best) { 
            continue 
        }
        foreach ($dll in Get-ChildItem -LiteralPath $best.Dir -Filter '*.dll' -File) {
            $key = $dll.Name.ToLowerInvariant()
            if (-not $map.ContainsKey($key)) { 
                $map[$key] = $dll.FullName 
            }
        }
    }

    # Fallback-Resolver, wird nur ausgelöst, wenn die Laufzeit eine Assembly nicht selbst
    # auflösen kann. Die Abbildung und der validierte libRoot werden über AppDomain.SetData
    # gespeichert, damit der Event-Handler (der außerhalb eines PowerShell-Gültigkeitsbereichs
    # aufgerufen wird) jederzeit darauf zugreifen kann.
    [System.AppDomain]::CurrentDomain.SetData('FillPDF_AssemblyMap', $map)
    [System.AppDomain]::CurrentDomain.SetData('FillPDF_AssemblyMapRoot', $libRoot)
    if (-not [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyResolveRegistered')) {
        [System.AppDomain]::CurrentDomain.add_AssemblyResolve({
            param($s, $e)
            $result = $null
            try {
                $displayName = if ($e) { $e.Name } else { $null }
                if ($displayName -and $displayName -notmatch '\.resources$') {
                    # CWE-427: Der Fallback löst nur noch Abhängigkeiten der Assemblies auf, die
                    # selbst aus dem validierten libRoot geladen wurden, und nur DLL-Pfade
                    # unterhalb dieses Roots. Eine in den gescannten Baum gepflanzte DLL, die
                    # keine vendored Assembly referenziert, wird so nie per LoadFrom geladen.
                    $root = [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyMapRoot')
                    $prefix = if ($root) { "$root".TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar } else { $null }
                    $requesting = if ($e) { $e.RequestingAssembly } else { $null }
                    $requestingLoc = if ($requesting) { $requesting.Location } else { $null }
                    if ($prefix -and $requestingLoc -and
                        $requestingLoc.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $simple = ([System.Reflection.AssemblyName]::new($displayName)).Name
                        $map = [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyMap')
                        $dll = if ($simple -and $map) { $map[$simple.ToLowerInvariant() + '.dll'] } else { $null }
                        if ($dll -and $dll.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                            $result = [System.Reflection.Assembly]::LoadFrom($dll)
                        }
                    }
                }
            } catch { }
            return $result
        })
        [System.AppDomain]::CurrentDomain.SetData('FillPDF_AssemblyResolveRegistered', $true)
    }

    # Alle iText-Assemblies explizit laden, itext.commons zuerst; der Rest wird bei Bedarf nachgeladen.
    $loaded = [System.AppDomain]::CurrentDomain.GetAssemblies() |
        ForEach-Object { $_.GetName().Name.ToLowerInvariant() }

    $itextDlls = $map.GetEnumerator() |
        Where-Object { $_.Key -like 'itext*.dll' } |
        Sort-Object -Property @{ Expression = { if ($_.Key -eq 'itext.commons.dll') { 0 } else { 1 } } }, Key |
        ForEach-Object { $_.Value }

    $result = @()
    foreach ($dll in $itextDlls) {
        $simple = [System.IO.Path]::GetFileNameWithoutExtension($dll).ToLowerInvariant()
        if ($loaded -contains $simple) {
            Write-Verbose "already loaded: $simple"
            continue
        }
        [void][System.Reflection.Assembly]::LoadFrom($dll)
        $loaded += $simple
        $result += $simple
        Write-Verbose "loaded $dll"
    }
    return $result
}
