# Probe 11: catch the poisoning event in the act.
# - Hooks FirstChanceException via compiled C# (works on any thread, including the
#   finalizer thread where PowerShell scriptblocks cannot run).
# - Runs one FillPdf.ps1 workload, then forces GC cycles with health checks.
# Any background NullReferenceException gets logged with its full stack.
$ErrorActionPreference = 'Continue'
Set-Location C:\Users\benja\projects\FillPDF
Get-ChildItem .\functions\*.ps1 -File | ForEach-Object { . $_.FullName }
[void](Import-iText)

$spyLog = 'C:\Users\benja\AppData\Local\Temp\fillpdf-probe\firstchance.txt'
if (Test-Path $spyLog) { Remove-Item $spyLog -Force }
$cs = @'
using System;
using System.IO;
public static class NreSpy {
    public static void Hook(String path) {
        AppDomain.CurrentDomain.FirstChanceException += (s, e) => {
            try {
                Exception ex = e.Exception;
                if (ex is NullReferenceException) {
                    var th = System.Threading.Thread.CurrentThread;
                    File.AppendAllText(path,
                        DateTime.Now.ToString("HH:mm:ss.fff")
                        + " NRE tid=" + th.ManagedThreadId
                        + " bg=" + th.IsBackground
                        + " name=" + (th.Name ?? "<null>")
                        + "\r\n" + (ex.StackTrace ?? "<null stack>") + "\r\n=====\r\n");
                }
            } catch { }
        };
    }
}
'@
Add-Type -TypeDefinition $cs -Language CSharp
[NreSpy]::Hook($spyLog)
Write-Output "spy hooked"

function Test-PlainLayout {
    try {
        $out = Join-Path $env:Temp ('fillpdf-flipcheck-' + [guid]::NewGuid().ToString('N') + '.pdf')
        $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($out))
        $page = $d.AddNewPage()
        $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($page)
        $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
        [void]$cv.Add([iText.Layout.Element.Paragraph]::new('flip check'))
        $d.Close()
        return $true
    } catch { return $false }
}

Write-Output ("baseline plain: " + $(if (Test-PlainLayout) { 'OK' } else { 'BROKEN' }))

Write-Output "### workload: one FillPdf.ps1 run"
& .\FillPdf.ps1 -Template (Resolve-Path .\test\pdf-templates\test_Notenzeugnis.pdf).Path -Data (Resolve-Path .\test\test-data\test_Notenzeugnis.xlsx).Path -Mapping (Resolve-Path .\test\test-mapping\mapping_Notenzeugnis.json).Path -OutputDir (Resolve-Path .\out).Path -NoFlatten 2>&1 | Select-Object -Last 1 | ForEach-Object { Write-Output ("  script: " + $_) }
Write-Output ("  after workload plain: " + $(if (Test-PlainLayout) { 'OK' } else { 'BROKEN' }))

Write-Output "### GC cycles with health checks"
$flipped = $false
for ($i = 1; $i -le 40 -and -not $flipped; $i++) {
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    $ok = Test-PlainLayout
    if (-not $ok) {
        Write-Output ("  GC cycle " + $i + ": plain=FLIPPED")
        $flipped = $true
    } elseif (($i % 5) -eq 0) {
        Write-Output ("  GC cycle " + $i + ": plain=OK")
    }
}
if (-not $flipped) { Write-Output "  no flip during GC cycles" }
Write-Output ("firstchance log lines: " + $(if (Test-Path $spyLog) { (Get-Content $spyLog | Measure-Object -Line).Lines } else { 0 }))
Write-Output "### probe11 done"
