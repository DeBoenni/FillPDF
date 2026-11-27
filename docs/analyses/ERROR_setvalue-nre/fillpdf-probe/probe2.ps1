# Probe 2: dump static (class-level) fields of the iText classes on the failure stack
# plus the font caches. Run in a session that shows the NRE; later diff against a fresh session.
$ErrorActionPreference = 'Continue'
$names = @(
    'iText.Layout.Renderer.LineRenderer',
    'iText.Layout.Renderer.RootRenderer',
    'iText.Layout.Renderer.CanvasRenderer',
    'iText.Layout.Renderer.TextRenderer',
    'iText.Layout.Renderer.ParagraphRenderer',
    'iText.Layout.Renderer.BlockRenderer',
    'iText.Forms.Form.Renderer.AbstractFormFieldRenderer',
    'iText.Forms.Fields.PdfFormAnnotation',
    'iText.Forms.Fields.PdfFormField',
    'iText.Layout.LayoutContext',
    'iText.Layout.Element.Paragraph',
    'iText.Layout.Font.FontProvider',
    'iText.IO.Font.FontProgramFactory',
    'iText.IO.Font.FontCache',
    'iText.Kernel.Font.PdfFontFactory',
    'iText.Kernel.Pdf.Canvas.PdfCanvas',
    'iText.Commons.Log.LoggerFactory'
)
foreach ($n in $names) {
    $type = $n -as [type]
    if ($null -eq $type) { Write-Output ($n + ' :: <TYPE NOT LOADED>'); continue }
    $flags = [System.Reflection.BindingFlags]'Static,NonPublic,Public'
    $fields = $type.GetFields($flags)
    if ($fields.Count -eq 0) { Write-Output ($n + ' :: <no static fields>'); continue }
    foreach ($f in $fields) {
        try {
            $v = $f.GetValue($null)
            if ($null -eq $v) { $s = '<null>' }
            elseif ($v -is [System.Collections.ICollection]) { $s = '<' + $v.GetType().Name + ' count=' + $v.Count + '>' }
            else {
                $s = $v.ToString()
                if ($s.Length -gt 100) { $s = $s.Substring(0, 100) + '...' }
            }
        } catch { $s = '<throws: ' + $_.Exception.Message + '>' }
        Write-Output ($n + ' :: ' + $f.Name + ' :: ' + $s)
    }
}
Write-Output ('ASSEMBLY COUNT: ' + ([AppDomain]::CurrentDomain.GetAssemblies().Count))
