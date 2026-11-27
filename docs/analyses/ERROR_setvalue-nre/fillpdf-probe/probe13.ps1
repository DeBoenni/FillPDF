# Probe 13: identify MethodTable constants seen in the faulting JIT code and resolve Property ID 123.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

Write-Output "### Property fields with value 123:"
foreach ($f in [iText.Layout.Properties.Property].GetFields()) {
    try {
        $v = $f.GetRawConstantValue()
        if ($v -eq 123) { Write-Output ("  " + $f.Name + " = " + $v) }
    } catch { }
}

Write-Output "### Property fields with small values 118-130 (context):"
foreach ($f in [iText.Layout.Properties.Property].GetFields()) {
    try {
        $v = $f.GetRawConstantValue()
        if ($v -ge 118 -and $v -le 130) { Write-Output ("  " + $f.Name + " = " + $v) }
    } catch { }
}

Write-Output "### TypeHandle values for candidate types:"
$names = @(
    'iText.Layout.Renderer.LineRenderer',
    'iText.Layout.Renderer.AbstractRenderer',
    'iText.Layout.Renderer.TextRenderer',
    'iText.Layout.Renderer.ParagraphRenderer',
    'iText.Layout.Renderer.BlockRenderer',
    'iText.Layout.Renderer.RootRenderer',
    'iText.Layout.Renderer.CanvasRenderer',
    'iText.Layout.LayoutContext',
    'iText.Layout.Renderer.LineLayoutContext',
    'iText.Layout.LayoutArea',
    'iText.Layout.RootLayoutArea',
    'iText.Kernel.Geom.Rectangle',
    'iText.Layout.Element.Paragraph',
    'iText.Layout.Element.Text',
    'iText.Layout.MinMaxWidth',
    'iText.Layout.Font.FontProvider',
    'iText.Layout.Font.FontSet',
    'iText.Kernel.Font.PdfFont',
    'iText.Kernel.Font.PdfType1Font',
    'iText.IO.Font.Type1Font',
    'iText.IO.Font.FontMetrics',
    'iText.IO.Font.otf.GlyphLine',
    'iText.Layout.Properties.OverflowPropertyValue',
    'iText.Layout.Properties.RenderingMode',
    'iText.Layout.Properties.Property',
    'iText.Layout.Properties.Common61Enum',
    'iText.Layout.Renderer.LineHeightHelper',
    'iText.Layout.Renderer.TextRenderer+TextRendererResult',
    'iText.Layout.Renderer.FlexLineResult'
)
foreach ($n in $names) {
    $t = $n -as [type]
    if ($null -eq $t) { Write-Output ("  <not found> " + $n); continue }
    Write-Output ("  MT " + ('0x{0:X16}' -f $t.TypeHandle.Value.ToInt64()) + "  " + $t.FullName)
}
Write-Output "### probe13 done"
