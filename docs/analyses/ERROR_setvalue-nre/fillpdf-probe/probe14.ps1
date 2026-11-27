# Probe 14: compare GetProperty<RenderingMode>(RENDERING_MODE) between sessions.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

Write-Output "### AbstractRenderer GetProperty overloads:"
foreach ($m in [iText.Layout.Renderer.AbstractRenderer].GetMethods([System.Reflection.BindingFlags]'Instance,NonPublic,Public')) {
    if ($m.Name -like 'GetProperty*' -or $m.Name -like 'GetOwnProperty*') {
        $ps = ($m.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ','
        Write-Output ("  " + $m.ReturnType.Name + " " + $m.Name + "<" + $(if ($m.IsGenericMethod) { ($m.GetGenericArguments() | ForEach-Object { $_.Name }) -join ',' } else { '-' }) + ">(" + $ps + ") static=" + $m.IsStatic)
    }
}

Write-Output "### invoke GetProperty[RenderingMode](123) on fresh renderers:"
$rm = [iText.Layout.Properties.RenderingMode]
$flags = [System.Reflection.BindingFlags]'Instance,NonPublic,Public'
$gmds = [iText.Layout.Renderer.AbstractRenderer].GetMethods($flags) | Where-Object { $_.IsGenericMethod -and $_.Name -eq 'GetProperty' }
Write-Output ("  generic GetProperty defs: " + $gmds.Count)
foreach ($g in $gmds) {
    $gp = ($g.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ','
    Write-Output ("  def: " + $g.ReturnType.Name + " GetProperty<...>(" + $gp + ")")
    try {
        $closed = $g.MakeGenericMethod($rm)
        $p = [iText.Layout.Element.Paragraph]::new('probe')
        $pr = $p.CreateRendererSubTree()
        $res = $closed.Invoke($pr, @(123))
        if ($null -eq $res) { Write-Output "    RESULT: <null>" }
        else { Write-Output ("    RESULT type=" + $res.GetType().Name + " val=" + $res.ToString()) }
    } catch {
        $in = $_.Exception.InnerException
        if ($null -eq $in) { $in = $_.Exception }
        Write-Output ("    INVOKE-FAIL: " + $in.GetType().Name + " " + $in.Message)
    }
}
Write-Output "### probe14 done"
