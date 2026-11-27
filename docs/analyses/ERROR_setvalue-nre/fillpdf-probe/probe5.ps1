# Probe 5: dump ALL static fields of all loaded iText assemblies, including one level
# into logger objects. Skips PdfName constants and byte[] arrays to keep output sane.
$ErrorActionPreference = 'Continue'
$flags = [System.Reflection.BindingFlags]'Static,NonPublic,Public'
$iflags = [System.Reflection.BindingFlags]'Instance,NonPublic,Public'
foreach ($asm in [AppDomain]::CurrentDomain.GetAssemblies()) {
    $an = $asm.GetName().Name
    if ($an -notlike 'itext*') { continue }
    Write-Output ("##### ASSEMBLY: " + $an)
    foreach ($type in $asm.GetTypes()) {
        if ($type.IsGenericTypeDefinition) { continue }
        if ($type.FullName -like 'iText.Kernel.Pdf.PdfName*') { continue }
        $fields = $null
        try { $fields = $type.GetFields($flags) } catch { continue }
        if ($null -eq $fields -or $fields.Count -eq 0) { continue }
        foreach ($f in $fields) {
            try { $v = $f.GetValue($null) } catch { continue }
            if ($null -eq $v) {
                Write-Output ($type.FullName + ' :: ' + $f.Name + ' :: <null>')
                continue
            }
            if ($v -is [Array]) { continue }
            if ($v.GetType().IsPrimitive) { continue }
            if ($v -is [string]) { continue }
            $s = $v.ToString()
            if ($s.Length -gt 80) { $s = $s.Substring(0, 80) + '...' }
            Write-Output ($type.FullName + ' :: ' + $f.Name + ' :: ' + $s + ' :: ' + $v.GetType().Name)
            # one level into logger-ish objects
            if ($v.GetType().Name -like '*Logger*' -or $v.GetType().Name -like '*LoggerFactory*') {
                foreach ($if in $v.GetType().GetFields($iflags)) {
                    try {
                        $iv = $if.GetValue($v)
                        if ($null -eq $iv) { $is = '<null>' } else {
                            $is = $iv.ToString(); if ($is.Length -gt 80) { $is = $is.Substring(0, 80) + '...' }
                            $is = $is + ' :: ' + $iv.GetType().Name
                        }
                    } catch { $is = '<throws>' }
                    Write-Output ('    ' + $type.FullName + ' :: ' + $f.Name + ' :: ' + $if.Name + ' :: ' + $is)
                }
            }
        }
    }
}
Write-Output "##### DONE"
