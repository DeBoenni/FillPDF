function Import-iText {
    <#
    .SYNOPSIS
        Loads iText and its NuGet dependencies from lib\ into the current runspace.

    .DESCRIPTION
        Call once from the main script (FillPDF.ps1 dot-sources this file, then calls
        Import-iText). Assemblies are loaded process-wide with [Reflection.Assembly]::LoadFrom,
        so they remain available in the main runspace after the function returns.

        The itext.* assemblies are loaded explicitly (itext.commons first). Any other
        dependency that the .NET runtime cannot resolve by itself (e.g. the NuGet
        packages under lib\) is served by a fallback AssemblyResolve handler.
        Safe to call multiple times.

    .PARAMETER LibPath
        Root folder with the unpacked NuGet packages. Defaults to <repo>\lib.

    .OUTPUTS
        The simple names of the iText assemblies that were loaded.
    #>
    [CmdletBinding()]
    param(
        [string]$LibPath
    )

    if (-not $LibPath) { $LibPath = Join-Path $PSScriptRoot '..' 'lib' }
    if (-not (Test-Path $LibPath)) {
        throw "iText library folder not found: '$LibPath'. Restore the NuGet packages into lib\ first."
    }
    $libRoot = (Resolve-Path $LibPath).Path
    $runtime = [Environment]::Version

    # Score a TFM folder name so each package uses the best folder the current runtime can load:
    # highest netX.Y <= runtime, then highest netstandard, then net4x as a last resort.
    $scoreTfm = {
        param([string]$name)
        if ($name -match '^net(\d+)\.(\d+)$') {
            $v = [version]"$($Matches[1]).$($Matches[2])"
            if ($v -le $runtime) { return 10000 + $v.Major * 100 + $v.Minor }
            return -1
        }
        if ($name -match '^netstandard(\d+)\.(\d+)$') { return 5000 + [int]$Matches[1] * 100 + [int]$Matches[2] }
        if ($name -match '^net(\d{2,3})$') { return 100 + [int]$Matches[1] }
        return -1
    }

    # Map assembly file name (lower case) -> dll path, best TFM folder per package wins.
    $map = @{}
    foreach ($pkg in Get-ChildItem $libRoot -Directory) {
        $pkgLib = Join-Path $pkg.FullName 'lib'
        if (-not (Test-Path $pkgLib)) { continue }
        $best = Get-ChildItem $pkgLib -Directory |
            ForEach-Object { [pscustomobject]@{ Dir = $_.FullName; Score = (& $scoreTfm $_.Name) } } |
            Where-Object { $_.Score -ge 0 } |
            Sort-Object Score -Descending |
            Select-Object -First 1
        if (-not $best) { continue }
        foreach ($dll in Get-ChildItem (Join-Path $best.Dir '*.dll') -File) {
            $key = $dll.Name.ToLowerInvariant()
            if (-not $map.ContainsKey($key)) { $map[$key] = $dll.FullName }
        }
    }

    # Fallback resolver, only fires when the runtime cannot resolve an assembly on its own.
    # The map is stored via AppDomain.SetData so the event handler (invoked outside any
    # PowerShell scope) can always reach it.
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

    # Load all itext assemblies explicitly, itext.commons first; the rest resolve on demand.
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
