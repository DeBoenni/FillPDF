# Probe 6: deep recursive dump of all static state in all iText* assemblies.
# depth-limited, cycle-guarded, collection counts; output meant for fresh-vs-broken diffing.
$ErrorActionPreference = 'Continue'
$visited = New-Object 'System.Collections.Generic.HashSet[long]'
$depthLimit = 3

function Dump-Val([object]$v, [string]$path, [int]$depth) {
    if ($null -eq $v) { Write-Output ($path + ' = <null>'); return }
    if ($depth -gt $script:depthLimit) { return }
    $t = $v.GetType()
    if ($t.IsPrimitive) { Write-Output ($path + ' = ' + $v.ToString() + ' :: ' + $t.Name); return }
    if ($t -eq [string]) { $s = $v.ToString(); if ($s.Length -gt 90) { $s = $s.Substring(0, 90) + '...' }; Write-Output ($path + ' = "' + $s + '"'); return }
    if ($t -eq [System.Type]) { Write-Output ($path + ' = <Type: ' + $v.FullName + '>'); return }
    if ($v -is [System.Array]) { Write-Output ($path + ' = <array ' + $t.Name + ' len=' + $v.Length + '>'); return }
    if ($v -is [System.Collections.ICollection]) {
        Write-Output ($path + ' = <' + $t.Name + ' count=' + $v.Count + '>')
        if ($v -is [System.Collections.IDictionary] -and $v.Count -le 40) {
            $i = 0
            foreach ($k in @($v.Keys)) {
                $vv = $v[$k]
                if ($null -eq $vv) { Write-Output ($path + '[' + $k + '] = <null>') }
                else { Dump-Val $vv ($path + '[' + $k + ']') ($depth + 1) }
                $i++
            }
        }
        return
    }
    if ($t -eq [System.Threading.Thread] -or $t.FullName -like '*IntPtr*' -or $t.FullName -like '*Runtime*') { Write-Output ($path + ' = <' + $t.Name + '>'); return }
    if ($v -is [System.Delegate]) { Write-Output ($path + ' = <delegate ' + $v.Method.DeclaringType.FullName + '::' + $v.Method.Name + '>'); return }
    $key = [long][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($v)
    if (-not $script:visited.Add($key)) { Write-Output ($path + ' = <cycle>'); return }
    Write-Output ($path + ' = <object ' + $t.FullName + '>')
    foreach ($f in $t.GetFields([System.Reflection.BindingFlags]'Instance,NonPublic,Public')) {
        if ($f.FieldType.IsPrimitive -or $f.FieldType -eq [string]) {
            try { Write-Output ($path + '.' + $f.Name + ' = ' + $f.GetValue($v).ToString() + ' :: ' + $f.FieldType.Name) } catch { }
        } else {
            try { Dump-Val ($f.GetValue($v)) ($path + '.' + $f.Name) ($depth + 1) } catch { }
        }
    }
}

$sflags = [System.Reflection.BindingFlags]'Static,NonPublic,Public'
foreach ($asm in [AppDomain]::CurrentDomain.GetAssemblies()) {
    $an = $asm.GetName().Name
    if ($an -notlike 'itext*') { continue }
    Write-Output ("##### ASSEMBLY: " + $an)
    foreach ($type in $asm.GetTypes()) {
        if ($type.IsGenericTypeDefinition) { continue }
        if ($type.FullName -like 'iText.Kernel.Pdf.PdfName*') { continue }
        if ($type.FullName -like '*Properties.Resources*') { continue }
        $fields = $null
        try { $fields = $type.GetFields($sflags) } catch { continue }
        if ($null -eq $fields -or $fields.Count -eq 0) { continue }
        foreach ($f in $fields) {
            try { Dump-Val ($f.GetValue($null)) ($type.FullName + '::' + $f.Name) 0 } catch { }
        }
    }
}
Write-Output "##### DONE"
