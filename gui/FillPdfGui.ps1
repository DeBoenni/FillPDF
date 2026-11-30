#Requires -Version 7.0

<#
.SYNOPSIS
    Startet die FillPDF-GUI (Proof of Concept).

.DESCRIPTION
    WPF-Oberfläche als dünne Schale um die CLI (Design: docs/adr/0008-gui-design-and-wpf-poc.md):
    Drag & Drop oder Dateidialog für PDF-Vorlage, Datendatei (CSV/XLSX) und Mapping-JSON;
    AcroForm-Feldnamen der Vorlage auslesen und per Auto-Mapping übernehmen; bearbeitbare
    Datentabelle (Zellen editieren, Zeilen hinzufügen/löschen, TSV aus der Zwischenablage
    einfügen); wählbares Ausgabeverzeichnis; Lauf als pwsh-Kindprozess an FillPdf.ps1 mit
    Protokoll und Exitcode; Ergebnisliste der geschriebenen PDFs mit Öffnen im System-Viewer.

    Die GUI lädt iText nie in ihrem eigenen langlebigen Prozess (ADR 0004): Feldnamen lesen,
    Datendateien lesen und der Fülllauf laufen alle in pwsh-Kindprozessen. Der Kern
    (FillPdf.ps1, functions/) bleibt unverändert; alle Validierung und Exitcodes liegen dort.

    Start: pwsh -STA -File gui\FillPdfGui.ps1  (WPF braucht STA; ohne -STA startet sich das
    Skript einmalig selbst mit -STA neu). Voraussetzung: Windows mit pwsh 7 und dem
    Windows-Desktop-Runtime (WPF; auf Windows 11 in-box).

    Datenfluss in den Kern: eine unbearbeitete Datendatei wird 1:1 als -Data durchgereicht
    (XLSX-Datumszellen bleiben datumstypisiert); eine bearbeitete Tabelle wird als temporäre
    semikolongetrennte CSV (UTF-8) im System-Temp übergeben. Das Mapping wird als temporäre
    JSON-Datei übergeben. Temp-Dateien werden nach dem Lauf gelöscht.

.NOTES
    PoC-Grenzen (ADR 0008): kein eingebetteter PDF-Viewer (System-Viewer via Start-Process),
    kein strukturierter Mapping-Editor (JSON-Textbox), keine Zeilenumbrüche in Zellwerten.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------------------------------------------- #
# STA-Garantie: WPF braucht STA. Ohne -STA einmalig mit -STA neu starten.

$apartment = [System.Threading.Thread]::CurrentThread.GetApartmentState()
if ($apartment -ne [System.Threading.ApartmentState]::STA) {
    $pwshExe = [Environment]::ProcessPath
    if ($pwshExe) {
        Start-Process -FilePath $pwshExe -ArgumentList @('-STA', '-NoProfile', '-File', $PSCommandPath) -Wait
        exit $LASTEXITCODE
    }
    [Console]::Error.WriteLine('Error: WPF requires an STA thread — start with: pwsh -STA -File gui\FillPdfGui.ps1')
    exit 1
}

try {
    Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase, System.Xaml
    Add-Type -AssemblyName System.Windows.Forms   # nur für den FolderBrowserDialog
}
catch {
    [Console]::Error.WriteLine('Error: WPF is not available. On Windows 10 install the .NET Desktop Runtime (Windows 11 ships it in-box), then start with: pwsh -STA -File gui\FillPdfGui.ps1')
    exit 1
}

# Reiner GUI-Helfer (TSV-Zwischenablage -> Spalten + Zeilen), ohne WPF testbar.
. (Join-Path $PSScriptRoot 'functions' 'ConvertFrom-ClipboardTable.ps1')

# ---------------------------------------------------------------------------------------------------------------- #
# Zustand

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:TemplatePath = ''
$script:DataPath = ''
$script:DataDirty = $false
$script:Columns = [string[]]@()
$script:Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
$script:RunProcess = $null
$script:TempDir = $null
$script:ButtonNames = @(
    'BtnBrowseTemplate', 'BtnFields', 'BtnBrowseData', 'BtnLoadData',
    'BtnBrowseMapping', 'BtnAutoMap', 'BtnPaste', 'BtnAddRow', 'BtnDelRow', 'BtnClear',
    'BtnBrowseOutput', 'BtnRun', 'BtnRefresh', 'BtnOpen', 'BtnOpenFolder'
)

# ---------------------------------------------------------------------------------------------------------------- #
# Hilfsfunktionen (UI)

function Set-Status {
    <#
    .SYNOPSIS
        Setzt den Text der Statuszeile.
    #>
    [CmdletBinding()]
    param([string]$Text)
    $script:Ui.TxtStatus.Text = $Text
}

function Add-Log {
    <#
    .SYNOPSIS
        Hängt eine Zeile an das Protokollfenster an (muss auf dem UI-Thread laufen).
    #>
    [CmdletBinding()]
    param([string]$Text)
    $script:Ui.TxtLog.AppendText($Text + [Environment]::NewLine)
    $script:Ui.TxtLog.ScrollToEnd()
}

function Set-FileLabel {
    <#
    .SYNOPSIS
        Zeigt den gewählten Dateipfad (oder einen Platzhalter) in einem Label an.
    #>
    [CmdletBinding()]
    param([string]$Path, [string]$ControlName)
    if ($Path) { $script:Ui[$ControlName].Text = $Path }
    else { $script:Ui[$ControlName].Text = '(keine Datei gewählt)' }
}

function Set-ButtonsEnabled {
    <#
    .SYNOPSIS
        (De)aktiviert alle Bedienelemente während eines Laufs.
    #>
    [CmdletBinding()]
    param([bool]$Enabled)
    foreach ($name in $script:ButtonNames) { $script:Ui[$name].IsEnabled = $Enabled }
}

function Update-TableInfo {
    <#
    .SYNOPSIS
        Aktualisiert die Anzeige "N Zeile(n) x M Spalte(n)".
    #>
    [CmdletBinding()]
    param()
    $script:Ui.TxtTableInfo.Text = '{0} Zeile(n) x {1} Spalte(n)' -f $script:Rows.Count, $script:Columns.Count
}

function Rebuild-GridColumns {
    <#
    .SYNOPSIS
        Baut die DataGrid-Spalten aus den aktuellen Spaltennamen neu auf (zweirichtiges Binding).
    #>
    [CmdletBinding()]
    param()
    $grid = $script:Ui.GridData
    $grid.Columns.Clear()
    foreach ($col in $script:Columns) {
        $dgc = [System.Windows.Controls.DataGridTextColumn]::new()
        $dgc.Header = $col
        $binding = [System.Windows.Data.Binding]::new("[$col]")
        $binding.Mode = [System.Windows.Data.BindingMode]::TwoWay
        $dgc.Binding = $binding
        $dgc.Width = [System.Windows.Controls.DataGridLength]::new(1, [System.Windows.Controls.DataGridLengthUnitType]::Star)
        $null = $grid.Columns.Add($dgc)
    }
}

function Refresh-OutputList {
    <#
    .SYNOPSIS
        Füllt die Ergebnisliste mit den PDFs im Ausgabeverzeichnis.
    #>
    [CmdletBinding()]
    param()
    $dir = $script:Ui.TxtOutputDir.Text.Trim()
    $script:Ui.LstOutput.Items.Clear()
    if ($dir -and (Test-Path -LiteralPath $dir -PathType Container)) {
        $files = @(Get-ChildItem -LiteralPath $dir -Filter '*.pdf' -File | Sort-Object LastWriteTime -Descending)
        foreach ($f in $files) { $null = $script:Ui.LstOutput.Items.Add($f) }
    }
}

# ---------------------------------------------------------------------------------------------------------------- #
# Kindprozess-Helfer: iText verlässt nie den GUI-Prozess (ADR 0004)

function Invoke-CoreCommand {
    <#
    .SYNOPSIS
        Führt ein Kommando in einem frischen pwsh-Kindprozess aus und gibt dessen stdout zurück.

    .DESCRIPTION
        Pfade werden über Umgebungsvariablen (FILLPDF_GUI_*) übergeben, damit keine
        Quoting-Probleme entstehen. Bei Exitcode != 0 wird die Fehlerausgabe geworfen.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$CommandText)
    $PSNativeCommandUseErrorActionPreference = $false
    $output = & [Environment]::ProcessPath -NoProfile -Command $CommandText 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw (($output | Out-String).Trim())
    }
    return ($output | Out-String).TrimEnd("`r", "`n")
}

function Read-TemplateFields {
    <#
    .SYNOPSIS
        Liest die AcroForm-Feldnamen der gewählten Vorlage in einem Kindprozess und in die Liste.

    .OUTPUTS
        Array der Feldnamen.
    #>
    [CmdletBinding()]
    param()
    $env:FILLPDF_GUI_ROOT = $script:RepoRoot
    $env:FILLPDF_GUI_TEMPLATE = $script:TemplatePath
    $json = Invoke-CoreCommand -CommandText (
        '. "$env:FILLPDF_GUI_ROOT/functions/Import-iText.ps1"; ' +
        '. "$env:FILLPDF_GUI_ROOT/functions/Get-PdfFieldNames.ps1"; ' +
        'Import-iText | Out-Null; ' +
        'ConvertTo-Json -Compress -InputObject @(Get-PdfFieldNames -Path $env:FILLPDF_GUI_TEMPLATE)'
    )
    $fields = @($json | ConvertFrom-Json)
    $script:Ui.LstFields.Items.Clear()
    foreach ($f in $fields) { $null = $script:Ui.LstFields.Items.Add($f) }
    return $fields
}

function Import-DataFile {
    <#
    .SYNOPSIS
        Lädt eine CSV/XLSX-Datendatei über einen Kindprozess in die Datentabelle.

    .DESCRIPTION
        Das Format bestimmt die Endung; CSV wird mit der eingestellten Codierung gelesen.
        Die Zeilen kommen als JSON zurück und werden zu pscustomobject-Zeilen der Tabelle.
        Setzt das Dirty-Flag zurück (Datei ist noch unbearbeitet).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)
    $env:FILLPDF_GUI_ROOT = $script:RepoRoot
    $env:FILLPDF_GUI_DATA = $Path
    $env:FILLPDF_GUI_ENCODING = $script:Ui.TxtEncoding.Text.Trim()
    $extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    switch ($extension) {
        '.csv' {
            $cmd = '. "$env:FILLPDF_GUI_ROOT/functions/Import-SemicolonCsv.ps1"; ' +
                '$rows = @(Import-SemicolonCsv -Path $env:FILLPDF_GUI_DATA -EncodingName $env:FILLPDF_GUI_ENCODING); ' +
                'ConvertTo-Json -Compress -Depth 6 -InputObject $rows'
        }
        '.xlsx' {
            $cmd = '. "$env:FILLPDF_GUI_ROOT/functions/Read-ExcelData.ps1"; ' +
                '$rows = @(Read-ExcelData -Path $env:FILLPDF_GUI_DATA); ' +
                'ConvertTo-Json -Compress -Depth 6 -InputObject $rows'
        }
        default { throw "unsupported data file format: '$extension'; supported formats are .csv and .xlsx" }
    }
    $json = Invoke-CoreCommand -CommandText $cmd
    $parsed = @($json | ConvertFrom-Json)
    if ($parsed.Count -eq 0) { throw "no data rows found in '$Path'" }
    $script:Columns = [string[]]@($parsed[0].PSObject.Properties.Name)
    $script:Rows.Clear()
    foreach ($row in $parsed) { $script:Rows.Add($row) }
    Rebuild-GridColumns
    $script:DataDirty = $false
    Update-TableInfo
}

function Load-MappingFile {
    <#
    .SYNOPSIS
        Lädt eine Mapping-JSON-Datei in das Bearbeitungsfeld.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)
    $script:Ui.TxtMappingJson.Text = Get-Content -LiteralPath $Path -Raw
    Set-FileLabel -Path $Path -ControlName 'TxtMapping'
    Set-Status ('Mapping geladen: ' + [System.IO.Path]::GetFileName($Path))
}

function New-AutoMapping {
    <#
    .SYNOPSIS
        Erzeugt ein Mapping, das jedes Vorlagenfeld auf die gleichnamige Spalte abbildet.
    #>
    [CmdletBinding()]
    param()
    $fields = @(Read-TemplateFields)
    if ($fields.Count -eq 0) { throw 'the template has no AcroForm fields' }
    $map = [ordered]@{}
    foreach ($f in $fields) { $map[$f] = $f }
    $script:Ui.TxtMappingJson.Text = $map | ConvertTo-Json -Depth 3
    Set-Status ('Auto-Mapping mit ' + $fields.Count + ' Feld(er) erzeugt. Spaltennamen in der Tabelle anpassen, falls nötig.')
}

# ---------------------------------------------------------------------------------------------------------------- #
# Lauf: FillPdf.ps1 als Kindprozess

function Start-FillRun {
    <#
    .SYNOPSIS
        Startet FillPdf.ps1 als Kindprozess mit den gewählten Eingaben und streamt das Protokoll.

    .DESCRIPTION
        Datenargument: unbearbeitete Datendatei 1:1, sonst temporäre semikolon-CSV aus der
        Tabelle. Mapping: temporäre JSON-Datei aus dem Bearbeitungsfeld. Temp-Verzeichnis wird
        nach dem Lauf gelöscht; Exitcode und Konsolenausgabe erscheinen in Log/Status.
    #>
    [CmdletBinding()]
    param()
    if (-not $script:TemplatePath -or -not (Test-Path -LiteralPath $script:TemplatePath -PathType Leaf)) {
        Set-Status 'Bitte zuerst eine vorhandene PDF-Vorlage wählen.'
        return
    }
    $mappingText = $script:Ui.TxtMappingJson.Text.Trim()
    if (-not $mappingText) {
        Set-Status 'Bitte zuerst ein Mapping laden oder Auto-Mapping erzeugen.'
        return
    }
    try { [void]($mappingText | ConvertFrom-Json) }
    catch { Set-Status 'Das Mapping ist kein gültiges JSON.'; return }

    $outputDir = $script:Ui.TxtOutputDir.Text.Trim()
    if (-not $outputDir) {
        $outputDir = Join-Path $script:RepoRoot 'out'
        $script:Ui.TxtOutputDir.Text = $outputDir
    }

    $useTable = -not ($script:DataPath -and -not $script:DataDirty)
    if ($useTable) {
        if ($script:Rows.Count -eq 0) { Set-Status 'Keine Daten: Datendatei laden oder Tabelle befüllen.'; return }
        if ($script:Columns.Count -eq 0) { Set-Status 'Keine Spalten in der Tabelle.'; return }
    }

    $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('FillPdfGui_' + [guid]::NewGuid().ToString('N'))
    try {
        if ($useTable) {
            $dataArg = Join-Path $script:TempDir 'data.csv'
            $script:Rows | Select-Object -Property $script:Columns |
                ConvertTo-Csv -Delimiter ';' -NoTypeInformation |
                Set-Content -LiteralPath $dataArg -Encoding utf8
        }
        else {
            $dataArg = $script:DataPath
        }
        $mappingArg = Join-Path $script:TempDir 'mapping.json'
        Set-Content -LiteralPath $mappingArg -Value $mappingText -Encoding utf8

        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.FileName = [Environment]::ProcessPath
        $argList = @(
            '-NoProfile', '-File', (Join-Path $script:RepoRoot 'FillPdf.ps1'),
            '-Template', $script:TemplatePath,
            '-Data', $dataArg,
            '-Mapping', $mappingArg,
            '-OutputDir', $outputDir
        )
        if ($script:Ui.ChkNoFlatten.IsChecked) { $argList += '-NoFlatten' }
        foreach ($a in $argList) { $psi.ArgumentList.Add($a) }
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false

        $proc = [System.Diagnostics.Process]::new()
        $proc.StartInfo = $psi
        $proc.EnableRaisingEvents = $true
        $proc.add_OutputDataReceived({
            param($s, $e)
            if ($null -ne $e.Data) {
                $null = $script:Ui.Window.Dispatcher.BeginInvoke([Action]{ Add-Log -Text $e.Data })
            }
        })
        $proc.add_ErrorDataReceived({
            param($s, $e)
            if ($null -ne $e.Data) {
                $null = $script:Ui.Window.Dispatcher.BeginInvoke([Action]{ Add-Log -Text ('Error: ' + $e.Data) })
            }
        })
        $proc.add_Exited({
            $p = $script:RunProcess
            $p.WaitForExit()
            $code = $p.ExitCode
            if ($script:TempDir -and (Test-Path -LiteralPath $script:TempDir)) {
                Remove-Item -LiteralPath $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            $null = $script:Ui.Window.Dispatcher.BeginInvoke([Action]{
                Set-ButtonsEnabled -Enabled $true
                Add-Log ('--- Ende des Laufs, Exitcode: {0} ---' -f $code)
                Set-Status ('Fertig — Exitcode {0}.' -f $code)
                Refresh-OutputList
            })
        })

        $script:RunProcess = $proc
        Add-Log ('--- Start: FillPdf.ps1 -Template ''{0}'' -Data ''{1}'' -OutputDir ''{2}''{3} ---' -f `
            [System.IO.Path]::GetFileName($script:TemplatePath), `
            [System.IO.Path]::GetFileName($dataArg), `
            $outputDir, `
            $(if ($script:Ui.ChkNoFlatten.IsChecked) { ' -NoFlatten' } else { '' }))
        [void]$proc.Start()
        $proc.BeginOutputReadLine()
        $proc.BeginErrorReadLine()
        Set-ButtonsEnabled -Enabled $false
        Set-Status 'Lauf gestartet …'
    }
    catch {
        if ($script:TempDir -and (Test-Path -LiteralPath $script:TempDir)) {
            Remove-Item -LiteralPath $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

# ---------------------------------------------------------------------------------------------------------------- #
# Drag & Drop

function Register-DropZone {
    <#
    .SYNOPSIS
        Verbindet eine Drop-Zone (Border) mit Dateityp-Prüfung und einer Datei-Aktion.

    .PARAMETER ControlName
        x:Name der Border im XAML.

    .PARAMETER Extensions
        Erlaubte Dateiendungen (klein, mit Punkt), z. B. @('.pdf').

    .PARAMETER OnFile
        Scriptblock, der mit dem ersten passenden Dateipfad aufgerufen wird.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ControlName,
        [Parameter(Mandatory = $true)][string[]]$Extensions,
        [Parameter(Mandatory = $true)][scriptblock]$OnFile
    )
    $zone = $script:Ui[$ControlName]
    $testExtensions = {
        param($e)
        if (-not $e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { return $false }
        $files = [string[]]$e.Data.GetData([System.Windows.DataFormats]::FileDrop)
        foreach ($f in $files) {
            if ($Extensions -contains [System.IO.Path]::GetExtension($f).ToLowerInvariant()) { return $true }
        }
        return $false
    }
    $zone.Add_DragEnter({
        param($s, $e)
        $ok = (& $testExtensions $e)
        $e.Effects = if ($ok) { [System.Windows.DragDropEffects]::Copy } else { [System.Windows.DragDropEffects]::None }
        $s.Background = if ($ok) { [System.Windows.Media.Brushes]::LightGreen } else { [System.Windows.Media.Brushes]::MistyRose }
        $e.Handled = $true
    })
    $zone.Add_DragOver({
        param($s, $e)
        $ok = (& $testExtensions $e)
        $e.Effects = if ($ok) { [System.Windows.DragDropEffects]::Copy } else { [System.Windows.DragDropEffects]::None }
        $e.Handled = $true
    })
    $zone.Add_DragLeave({
        param($s, $e)
        $s.Background = [System.Windows.Media.Brushes]::WhiteSmoke
        $e.Handled = $true
    })
    $zone.Add_Drop({
        param($s, $e)
        if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
            $files = [string[]]$e.Data.GetData([System.Windows.DataFormats]::FileDrop)
            foreach ($f in $files) {
                if ($Extensions -contains [System.IO.Path]::GetExtension($f).ToLowerInvariant()) {
                    & $OnFile $f
                    break
                }
            }
        }
        $s.Background = [System.Windows.Media.Brushes]::WhiteSmoke
        $e.Handled = $true
    })
}

# ---------------------------------------------------------------------------------------------------------------- #
# XAML laden und Steuerelemente verknüpfen

$xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'FillPdfGui.xaml') -Raw
$window = [System.Windows.Window][Windows.Markup.XamlReader]::Parse($xaml)

$script:Ui = @{ Window = $window }
foreach ($name in @(
    'DropTemplate', 'BtnBrowseTemplate', 'TxtTemplate', 'BtnFields', 'LstFields',
    'DropData', 'BtnBrowseData', 'TxtData', 'TxtEncoding', 'BtnLoadData',
    'DropMapping', 'BtnBrowseMapping', 'TxtMapping', 'BtnAutoMap', 'TxtMappingJson',
    'GridData', 'BtnPaste', 'BtnAddRow', 'BtnDelRow', 'BtnClear', 'TxtTableInfo',
    'TxtOutputDir', 'BtnBrowseOutput', 'ChkNoFlatten', 'BtnRun', 'TxtRunStatus', 'TxtLog',
    'LstOutput', 'BtnRefresh', 'BtnOpen', 'BtnOpenFolder', 'TxtStatus'
)) {
    $script:Ui[$name] = $window.FindName($name)
}

# ---------------------------------------------------------------------------------------------------------------- #
# Ereignisbehandlung

Register-DropZone -ControlName 'DropTemplate' -Extensions @('.pdf') -OnFile {
    param($file)
    $script:TemplatePath = $file
    Set-FileLabel -Path $file -ControlName 'TxtTemplate'
    try {
        $count = @(Read-TemplateFields).Count
        Set-Status ('Vorlage geladen, ' + $count + ' Feld(er) gelesen: ' + [System.IO.Path]::GetFileName($file))
    }
    catch {
        Add-Log ('Feldnamen konnten nicht gelesen werden: ' + $_.Exception.Message)
        Set-Status 'Vorlage geladen, Feldnamen siehe Protokoll.'
    }
}

Register-DropZone -ControlName 'DropData' -Extensions @('.csv', '.xlsx') -OnFile {
    param($file)
    $script:DataPath = $file
    Set-FileLabel -Path $file -ControlName 'TxtData'
    try {
        Import-DataFile -Path $file
        Set-Status ('Datendatei in Tabelle geladen: ' + $script:Ui.TxtTableInfo.Text)
    }
    catch {
        Add-Log ('Datendatei konnte nicht gelesen werden: ' + $_.Exception.Message)
        Set-Status 'Fehler beim Laden der Datendatei — siehe Protokoll.'
    }
}

Register-DropZone -ControlName 'DropMapping' -Extensions @('.json') -OnFile {
    param($file)
    try { Load-MappingFile -Path $file }
    catch { Add-Log ('Mapping konnte nicht geladen werden: ' + $_.Exception.Message) }
}

$script:Ui.BtnBrowseTemplate.Add_Click({
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = 'PDF-Vorlage (*.pdf)|*.pdf'
    if ($dlg.ShowDialog($script:Ui.Window) -eq $true) {
        $script:TemplatePath = $dlg.FileName
        Set-FileLabel -Path $script:TemplatePath -ControlName 'TxtTemplate'
        try {
            $count = @(Read-TemplateFields).Count
            Set-Status ('Vorlage geladen, ' + $count + ' Feld(er) gelesen.')
        }
        catch { Add-Log ('Feldnamen konnten nicht gelesen werden: ' + $_.Exception.Message) }
    }
})

$script:Ui.BtnFields.Add_Click({
    if (-not $script:TemplatePath) { Set-Status 'Bitte zuerst eine PDF-Vorlage wählen.'; return }
    try {
        $count = @(Read-TemplateFields).Count
        Set-Status ($count.ToString() + ' Feld(er) in der Vorlage.')
    }
    catch {
        Add-Log ('Fehler: ' + $_.Exception.Message)
        Set-Status 'Feldnamen konnten nicht gelesen werden — siehe Protokoll.'
    }
})

$script:Ui.BtnBrowseData.Add_Click({
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = 'Datendateien (*.csv;*.xlsx)|*.csv;*.xlsx|Alle Dateien (*.*)|*.*'
    if ($dlg.ShowDialog($script:Ui.Window) -eq $true) {
        $script:DataPath = $dlg.FileName
        Set-FileLabel -Path $script:DataPath -ControlName 'TxtData'
        try { Import-DataFile -Path $script:DataPath }
        catch {
            Add-Log ('Datendatei konnte nicht gelesen werden: ' + $_.Exception.Message)
            Set-Status 'Fehler beim Laden der Datendatei — siehe Protokoll.'
        }
    }
})

$script:Ui.BtnLoadData.Add_Click({
    if (-not $script:DataPath) { Set-Status 'Bitte zuerst eine Datendatei wählen.'; return }
    try {
        Import-DataFile -Path $script:DataPath
        Set-Status 'Datendatei in Tabelle geladen: ' + $script:Ui.TxtTableInfo.Text
    }
    catch {
        Add-Log ('Fehler: ' + $_.Exception.Message)
        Set-Status 'Datendatei konnte nicht gelesen werden — siehe Protokoll.'
    }
})

$script:Ui.BtnBrowseMapping.Add_Click({
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = 'Mapping (*.json)|*.json|Alle Dateien (*.*)|*.*'
    if ($dlg.ShowDialog($script:Ui.Window) -eq $true) {
        try { Load-MappingFile -Path $dlg.FileName }
        catch { Add-Log ('Mapping konnte nicht geladen werden: ' + $_.Exception.Message) }
    }
})

$script:Ui.BtnAutoMap.Add_Click({
    if (-not $script:TemplatePath) { Set-Status 'Bitte zuerst eine PDF-Vorlage wählen.'; return }
    try { New-AutoMapping }
    catch {
        Add-Log ('Fehler: ' + $_.Exception.Message)
        Set-Status 'Auto-Mapping fehlgeschlagen — siehe Protokoll.'
    }
})

$script:Ui.BtnPaste.Add_Click({
    try {
        $text = [System.Windows.Clipboard]::GetText()
        if ([string]::IsNullOrWhiteSpace($text)) { Set-Status 'Die Zwischenablage enthält keinen Text.'; return }
        $table = ConvertFrom-ClipboardTable -Text $text
        if ($table.Columns.Count -eq 0) { Set-Status 'Kein Tabellen-Inhalt in der Zwischenablage.'; return }
        $sameHeader = ($script:Columns.Count -gt 0) -and (($table.Columns -join "`t") -eq ($script:Columns -join "`t"))
        if ($sameHeader) {
            foreach ($row in $table.Rows) { $script:Rows.Add($row) }
            Set-Status ('{0} Zeile(n) angehängt.' -f $table.Rows.Count)
        }
        else {
            $script:Columns = [string[]]@($table.Columns)
            $script:Rows.Clear()
            foreach ($row in $table.Rows) { $script:Rows.Add($row) }
            Rebuild-GridColumns
            Set-Status ('Tabelle ersetzt: {0} Zeile(n), {1} Spalte(n).' -f $table.Rows.Count, $script:Columns.Count)
        }
        $script:DataDirty = $true
        Update-TableInfo
    }
    catch {
        Add-Log ('Fehler beim Einfügen: ' + $_.Exception.Message)
        Set-Status 'Einfügen fehlgeschlagen — siehe Protokoll.'
    }
})

$script:Ui.BtnAddRow.Add_Click({
    if ($script:Columns.Count -eq 0) {
        Set-Status 'Zuerst Daten laden oder aus der Zwischenablage einfügen (liefert die Spalten).'
        return
    }
    $hash = [ordered]@{}
    foreach ($col in $script:Columns) { $hash[$col] = '' }
    $script:Rows.Add([pscustomobject]$hash)
    $script:DataDirty = $true
    Update-TableInfo
    Set-Status 'Leere Zeile hinzugefügt.'
})

$script:Ui.BtnDelRow.Add_Click({
    $selected = @($script:Ui.GridData.SelectedItems)
    if ($selected.Count -eq 0) { Set-Status 'Keine Zeile ausgewählt.'; return }
    foreach ($item in $selected) { $null = $script:Rows.Remove($item) }
    $script:DataDirty = $true
    Update-TableInfo
    Set-Status ('{0} Zeile(n) gelöscht.' -f $selected.Count)
})

$script:Ui.BtnClear.Add_Click({
    $script:Rows.Clear()
    $script:Columns = [string[]]@()
    Rebuild-GridColumns
    $script:DataDirty = $true
    Update-TableInfo
    Set-Status 'Tabelle geleert.'
})

$script:Ui.BtnBrowseOutput.Add_Click({
    $dlg = [System.Windows.Forms.FolderBrowserDialog]::new()
    $dlg.Description = 'Ausgabeverzeichnis für die gefüllten PDFs'
    $current = $script:Ui.TxtOutputDir.Text.Trim()
    if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dlg.SelectedPath = $current }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:Ui.TxtOutputDir.Text = $dlg.SelectedPath
        Refresh-OutputList
    }
})

$script:Ui.BtnRun.Add_Click({
    try { Start-FillRun }
    catch {
        Add-Log ('Fehler: ' + $_.Exception.Message)
        Set-Status 'Fehler — siehe Protokoll.'
        Set-ButtonsEnabled -Enabled $true
    }
})

$script:Ui.BtnRefresh.Add_Click({ Refresh-OutputList })

function Open-SelectedOutput {
    <#
    .SYNOPSIS
        Öffnet die ausgewählte Ergebnis-PDF im System-Viewer bzw. im Explorer.
    #>
    [CmdletBinding()]
    param([switch]$InExplorer)
    $selected = $script:Ui.LstOutput.SelectedItem
    if ($selected -isnot [System.IO.FileInfo]) { Set-Status 'Bitte zuerst eine PDF in der Ergebnisliste wählen.'; return }
    if ($InExplorer) {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $selected.FullName + '"')
    }
    else {
        Start-Process -LiteralPath $selected.FullName
    }
}

$script:Ui.BtnOpen.Add_Click({ Open-SelectedOutput })
$script:Ui.BtnOpenFolder.Add_Click({ Open-SelectedOutput -InExplorer })
$script:Ui.LstOutput.Add_MouseDoubleClick({ param($s, $e) Open-SelectedOutput })

$window.add_Closing({
    if ($script:RunProcess -and -not $script:RunProcess.HasExited) {
        try { $script:RunProcess.Kill($true) } catch { }
    }
})

# ---------------------------------------------------------------------------------------------------------------- #
# Start

$script:Ui.GridData.ItemsSource = $script:Rows
$script:Ui.TxtOutputDir.Text = Join-Path $script:RepoRoot 'out'
Set-FileLabel -Path '' -ControlName 'TxtTemplate'
Set-FileLabel -Path '' -ControlName 'TxtData'
$script:Ui.TxtMapping.Text = '(kein Mapping geladen)'
Update-TableInfo
Set-Status 'Bereit. Vorlage per Drag & Drop oder Dialog wählen.'
$null = $window.ShowDialog()
