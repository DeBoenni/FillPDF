# Probe 7: catch the NRE and map its IL offset to the exact faulting call.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

function Analyze-Nre([string]$label) {
    $exc = $Error[0].Exception
    while ($null -ne $exc -and $exc.GetType().FullName -ne 'System.NullReferenceException') { $exc = $exc.InnerException }
    if ($null -eq $exc) { Write-Output ($label + ': no NRE found'); return }
    $st = New-Object System.Diagnostics.StackTrace($exc, $false)
    $frame = $st.GetFrame(0)
    $mb = $frame.GetMethod()
    $ilo = $frame.GetILOffset()
    Write-Output ("=== " + $label + " ===")
    Write-Output ("METHOD: " + $mb.DeclaringType.FullName + "::" + $mb.Name)
    Write-Output ("IL OFFSET: " + $ilo)
    $il = $mb.GetMethodBody().GetILAsByteArray()
    Write-Output ("IL LEN: " + $il.Length)
    $start = [Math]::Max(0, $ilo - 48)
    $end = [Math]::Min($il.Length - 1, $ilo + 8)
    $hex = ($il[$start..$end] | ForEach-Object { $_.ToString('X2') }) -join ' '
    Write-Output ("IL WINDOW: " + $hex)
    $module = $mb.Module
    for ($i = $start; $i -le ($end - 4); $i++) {
        $op = $il[$i]
        if ($op -eq 0x6F -or $op -eq 0x28) {
            $tok = [int]$il[$i+1] -bor ([int]$il[$i+2] -shl 8) -bor ([int]$il[$i+3] -shl 16) -bor ([int]$il[$i+4] -shl 24)
            $kind = 'call'
            if ($op -eq 0x6F) { $kind = 'callvirt' }
            try {
                $m = $module.ResolveMethod($tok)
                Write-Output ("  @" + $i + " " + $kind + " -> " + $m.DeclaringType.FullName + "::" + $m.Name)
            } catch {
                Write-Output ("  @" + $i + " " + $kind + " -> token 0x" + $tok.ToString('X8') + " (resolve failed)")
            }
        }
    }
}

Write-Output "### scenario 1: plain paragraph layout"
try {
    $out = Join-Path $env:TEMP ('fillpdf-probe-plain-' + [guid]::NewGuid().ToString('N') + '.pdf')
    $doc2 = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
    $page = $doc2.AddNewPage()
    $pdfCanvas = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
    $cv = [iText.Layout.Canvas]::new($pdfCanvas, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    $p = [iText.Layout.Element.Paragraph]::new('Hello layout')
    [void]$cv.Add($p)
    $doc2.Close()
    Write-Output "PLAIN LAYOUT OK (unexpected)"
} catch { Analyze-Nre 'PLAIN LAYOUT' }

Write-Output "### scenario 2: form field SetValue (small template)"
try {
    $t2 = (Resolve-Path .\test\pdf-templates\test.pdf).Path
    $o2 = Join-Path $env:TEMP ('fillpdf-probe-form-' + [guid]::NewGuid().ToString('N') + '.pdf')
    $doc3 = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($t2), [iText.Kernel.Pdf.PdfWriter]::new($o2))
    $form3 = [iText.Forms.PdfAcroForm]::GetAcroForm($doc3, $false)
    $f3 = $form3.GetField('Textfeld 1')
    [void]$f3.SetValue('Analyzed')
    $doc3.Close()
    Write-Output "SETVALUE OK (unexpected)"
} catch { Analyze-Nre 'SETVALUE' }
Write-Output "### probe7 done"
