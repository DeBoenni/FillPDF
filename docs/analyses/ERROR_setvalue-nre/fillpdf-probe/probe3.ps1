# Probe 3: dump the process-global FontCache entries and their internal state.
$ErrorActionPreference = 'Continue'
$cacheType = [iText.IO.Font.FontCache]
$mapField = $cacheType.GetField('fontCache', [System.Reflection.BindingFlags]'Static,NonPublic')
$dict = $mapField.GetValue($null)
Write-Output ("CACHE TYPE: " + $dict.GetType().FullName)
foreach ($key in @($dict.Keys)) {
    $val = $dict[$key]
    Write-Output ("KEY: " + $key)
    if ($null -eq $val) { Write-Output "  VAL: <null>"; continue }
    Write-Output ("  VAL TYPE: " + $val.GetType().FullName)
    $flags = [System.Reflection.BindingFlags]'Instance,NonPublic,Public'
    foreach ($f in $val.GetType().GetFields($flags)) {
        try {
            $v = $f.GetValue($val)
            if ($null -eq $v) { $s = '<null>' }
            elseif ($v -is [System.Collections.ICollection]) { $s = '<' + $v.GetType().Name + ' count=' + $v.Count + '>' }
            else {
                $s = $v.ToString()
                if ($s.Length -gt 60) { $s = $s.Substring(0, 60) + '...' }
            }
        } catch { $s = '<throws: ' + $_.Exception.Message + '>' }
        Write-Output ("  " + $f.FieldType.Name + ' ' + $f.Name + ' = ' + $s)
    }
}
Write-Output "=== fontRegisterProvider ==="
$frp = [iText.IO.Font.FontProgramFactory].GetField('fontRegisterProvider', [System.Reflection.BindingFlags]'Static,NonPublic').GetValue($null)
if ($frp) {
    foreach ($f in $frp.GetType().GetFields([System.Reflection.BindingFlags]'Instance,NonPublic,Public')) {
        try {
            $v = $f.GetValue($frp)
            if ($null -eq $v) { $s = '<null>' }
            elseif ($v -is [System.Collections.ICollection]) { $s = '<' + $v.GetType().Name + ' count=' + $v.Count + '>' }
            else { $s = $v.ToString(); if ($s.Length -gt 60) { $s = $s.Substring(0, 60) + '...' } }
        } catch { $s = '<throws>' }
        Write-Output ("  " + $f.FieldType.Name + ' ' + $f.Name + ' = ' + $s)
    }
} else { Write-Output "  <null>" }
