# Probe 8: full assembly inventory, duplicate detection.
$ErrorActionPreference = 'Continue'
$all = [AppDomain]::CurrentDomain.GetAssemblies()
Write-Output ("COUNT: " + $all.Count)
$all | Sort-Object { $_.FullName } | ForEach-Object { Write-Output ("ASM: " + $_.FullName + " | loc=" + $(if ($_.IsDynamic) { '<dynamic>' } else { $_.Location })) }
Write-Output "### duplicates by simple name:"
$all | Group-Object { $_.GetName().Name } | Where-Object { $_.Count -gt 1 } | ForEach-Object {
    Write-Output ("DUP: " + $_.Name + " x" + $_.Count)
    $_.Group | ForEach-Object { Write-Output ("    " + $_.FullName + " | " + $(if ($_.IsDynamic) { '<dynamic>' } else { $_.Location })) }
}
Write-Output "### probe8 done"
