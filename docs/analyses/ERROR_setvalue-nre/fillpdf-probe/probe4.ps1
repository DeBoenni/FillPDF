# Probe 4: component isolation in the broken session.
# A) font creation + glyph metrics, B) plain layout draw (Paragraph via Canvas),
# C) deep dump of the cached FontPrograms' FontMetrics internals.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

Write-Output "=== A: font creation ==="
try {
    $font = [iText.Kernel.Font.PdfFontFactory]::CreateFont('Helvetica')
    Write-Output ("FONT OK: " + $font.GetType().Name)
    $w = $font.GetWidth('Hello World')
    Write-Output ("WIDTH OK: " + $w)
} catch {
    Write-Output ("FONT FAIL: " + $_.Exception.InnerException.GetType().FullName + " " + $_.Exception.InnerException.Message)
}

Write-Output "=== B: plain layout (Paragraph on Canvas, no form) ==="
try {
    $out = Join-Path $env:TEMP ('fillpdf-probe-plain-' + [guid]::NewGuid().ToString('N') + '.pdf')
    $doc2 = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
    $page = $doc2.AddNewPage()
    $pdfCanvas = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
    $cv = [iText.Layout.Canvas]::new($pdfCanvas, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    $p = [iText.Layout.Element.Paragraph]::new('Hello layout')
    [void]$cv.Add($p)
    $doc2.Close()
    Write-Output "PLAIN LAYOUT OK"
} catch {
    Write-Output ("PLAIN LAYOUT FAIL: " + $_.Exception.InnerException.GetType().FullName)
}

Write-Output "=== C: FontCache internals (fontMetrics + fontIdentification) ==="
$dict = [iText.IO.Font.FontCache].GetField('fontCache', [System.Reflection.BindingFlags]'Static,NonPublic').GetValue($null)
foreach ($key in @($dict.Keys)) {
    $val = $dict[$key]
    $fm = $val.GetType().GetField('fontMetrics', [System.Reflection.BindingFlags]'Instance,NonPublic').GetValue($val)
    Write-Output ("FONT: " + $val.GetType().Name + " / " + $key.ToString())
    if ($null -eq $fm) { Write-Output "  fontMetrics: <null>"; continue }
    foreach ($f in $fm.GetType().GetFields([System.Reflection.BindingFlags]'Instance,NonPublic,Public')) {
        try {
            $v = $f.GetValue($fm)
            if ($null -eq $v) { $s = '<null>' }
            elseif ($v -is [System.Collections.ICollection]) { $s = '<' + $v.GetType().Name + ' count=' + $v.Count + '>' }
            elseif ($v -is [Array]) { $s = '[' + ($v -join ',') + ']' }
            else { $s = $v.ToString() }
        } catch { $s = '<throws>' }
        Write-Output ("  " + $f.FieldType.Name + ' ' + $f.Name + ' = ' + $s)
    }
}
Write-Output "=== probe4 done ==="
