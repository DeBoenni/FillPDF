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
        Mehrfaches Aufrufen ist unbedenklich.

    .PARAMETER LibPath
        Stammordner mit den entpackten NuGet-Paketen. Standardwert: <repo>\lib.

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
    if (-not (Test-Path $LibPath)) {
        throw "iText library folder not found: '$LibPath'. Restore the NuGet packages into lib\ first."
    }
    $libRoot = (Resolve-Path $LibPath).Path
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
    foreach ($pkg in Get-ChildItem $libRoot -Directory) {
        $pkgLib = Join-Path $pkg.FullName 'lib'
        if (-not (Test-Path $pkgLib)) { 
            continue 
        }
        $best = Get-ChildItem $pkgLib -Directory |
            ForEach-Object { [pscustomobject]@{ Dir = $_.FullName; Score = (& $scoreTfm $_.Name) } } |
            Where-Object { $_.Score -ge 0 } |
            Sort-Object Score -Descending |
            Select-Object -First 1
        if (-not $best) { 
            continue 
        }
        foreach ($dll in Get-ChildItem (Join-Path $best.Dir '*.dll') -File) {
            $key = $dll.Name.ToLowerInvariant()
            if (-not $map.ContainsKey($key)) { 
                $map[$key] = $dll.FullName 
            }
        }
    }

    # Fallback-Resolver, wird nur ausgelöst, wenn die Laufzeit eine Assembly nicht selbst
    # auflösen kann. Die Abbildung wird über AppDomain.SetData gespeichert, damit der
    # Event-Handler (der außerhalb eines PowerShell-Gültigkeitsbereichs aufgerufen wird)
    # jederzeit darauf zugreifen kann.
    [System.AppDomain]::CurrentDomain.SetData('FillPDF_AssemblyMap', $map)
    if (-not [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyResolveRegistered')) {
        [System.AppDomain]::CurrentDomain.add_AssemblyResolve({
            param($s, $e)
            $result = $null
            try {
                $displayName = if ($e) { $e.Name } else { $null }
                if ($displayName -and $displayName -notmatch '\.resources$') {
                    $simple = ([System.Reflection.AssemblyName]::new($displayName)).Name
                    $map = [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyMap')
                    if ($simple -and $map -and $map.ContainsKey($simple.ToLowerInvariant() + '.dll')) {
                        $result = [System.Reflection.Assembly]::LoadFrom($map[$simple.ToLowerInvariant() + '.dll'])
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
