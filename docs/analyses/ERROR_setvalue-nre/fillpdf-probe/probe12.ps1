# Probe 12: discriminate the poisoned code path in a broken session.
# A) bare paragraph (control, expected FAIL)
# B) paragraph with explicit PdfFont
# C) paragraph with font family string (FontProvider path)
# D) canvas with explicitly provided FontProvider + family string
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

function Try-Draw([string]$label, [scriptblock]$block) {
    try {
        & $block
        Write-Output ($label + ": OK")
    } catch {
        $inner = $_.Exception.InnerException
        $t = '?'
        if ($inner) { $t = $inner.GetType().Name }
        Write-Output ($label + ": FAIL (" + $t + ")")
    }
}

$mkOut = { Join-Path $env:Temp ('fillpdf-p12-' + [guid]::NewGuid().ToString('N') + '.pdf') }

Try-Draw 'A bare paragraph' {
    $out = & $mkOut
    $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
    $page = $d.AddNewPage()
    $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
    $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    [void]$cv.Add([iText.Layout.Element.Paragraph]::new('bare text'))
    $d.Close()
}

$font = [iText.Kernel.Font.PdfFontFactory]::CreateFont('Helvetica')
Try-Draw 'B explicit PdfFont on paragraph' {
    $out = & $mkOut
    $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
    $page = $d.AddNewPage()
    $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
    $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    $p = [iText.Layout.Element.Paragraph]::new('explicit font text')
    $p.SetFont($font)
    [void]$cv.Add($p)
    $d.Close()
}

Try-Draw 'C explicit PdfFont on Text inside paragraph' {
    $out = & $mkOut
    $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
    $page = $d.AddNewPage()
    $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
    $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    $t = [iText.Layout.Element.Text]::new('text with font')
    $t.SetFont($font)
    $p = [iText.Layout.Element.Paragraph]::new()
    [void]$p.Add($t)
    [void]$cv.Add($p)
    $d.Close()
}

Try-Draw 'D canvas with FontProvider + family string' {
    $out = & $mkOut
    $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
    $page = $d.AddNewPage()
    $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
    $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    $fp = [iText.Layout.Font.FontProvider]::new()
    [void]$fp.AddFont($font)
    $cv.SetFontProvider($fp)
    $p = [iText.Layout.Element.Paragraph]::new('provider text')
    $p.SetFont('Helvetica')
    [void]$cv.Add($p)
    $d.Close()
}

Write-Output "### probe12 done"
