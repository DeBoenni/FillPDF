#Requires -Version 7.0

<#
.SYNOPSIS
    Startet die FillPDF-GUI (Proof of Concept).

.DESCRIPTION
    WPF-Oberfläche als dünne Schale um die CLI (Design: docs/adr/0008-gui-design-and-wpf-poc.md,
    Erweiterung: docs/adr/0009-gui-extension-manual-table-mapping-editor-themes.md):
    Drag & Drop oder Dateidialog für PDF-Vorlage, Datendatei (CSV/XLSX) und Mapping-JSON;
    AcroForm-Feldnamen der Vorlage auslesen und per Auto-Mapping übernehmen; bearbeitbare
    Datentabelle (manuell über 'Neue Tabelle …' mit eigenen Spalten erstellen, Datei laden,
    TSV aus der Zwischenablage einfügen, Zellen editieren, Zeilen und Spalten
    hinzufügen/löschen/umbenennen, Tabelle als CSV speichern); strukturierter Mapping-Editor
    (Grid: PDF-Feld → Spalte) mit JSON-Rohansicht und expliziter Sync-Richtung; Menüleiste mit
    Thema (Hell/Dunkel) und Über-Dialog; wählbares Ausgabeverzeichnis; Lauf als
    pwsh-Kindprozess an FillPdf.ps1 mit Protokoll und Exitcode; Ergebnisliste der
    geschriebenen PDFs mit Öffnen im System-Viewer.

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
    PoC-Grenzen (ADR 0008/0009): kein eingebetteter PDF-Viewer (System-Viewer via
    Start-Process); erweiterte Mapping-Specs (variable/env/value/concat + dateFormat) bleiben
    in der JSON-Rohansicht editierbar, das Grid zeigt nur einfache Feld→Spalte-Einträge;
    keine Zeilenumbrüche in Zellwerten; Themen werden nicht persistiert (bewusst, ADR 0009).

.PARAMETER Layout
    Name einer XAML-Datei direkt in gui\ (z. B. 'FillPdfGui.v2.xaml'), die das Fensterlayout
    bestimmt (ADR 0010: Layout-Varianten). Default: 'FillPdfGui.xaml'. Alle Layouts müssen
    dieselbe x:Name-Steuerelementmenge liefern — das ist der Vertrag, den dieses Skript
    verdrahtet (per test/FillPdfGui.Tests.ps1 geprüft).
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidatePattern('^[^\\/:*?"<>|]+\.xaml$')]
    [string]$Layout = 'FillPdfGui.xaml'
)

$ErrorActionPreference = 'Stop'

# Layout-Datei: nur ein nackter Dateiname in gui/ (ValidatePattern sperrt Pfad-Trenner),
# zusätzlich explizit prüfen, bevor gelesen wird.
$script:LayoutPath = Join-Path $PSScriptRoot $Layout
if (-not (Test-Path -LiteralPath $script:LayoutPath -PathType Leaf)) {
    [Console]::Error.WriteLine("Error: Layout '$Layout' not found — expected a .xaml file name directly in gui/")
    exit 1
}

# ---------------------------------------------------------------------------------------------------------------- #
# STA-Garantie: WPF braucht STA. Ohne -STA einmalig mit -STA neu starten (-Layout wird mitgegeben).

$apartment = [System.Threading.Thread]::CurrentThread.GetApartmentState()
if ($apartment -ne [System.Threading.ApartmentState]::STA) {
    $pwshExe = [Environment]::ProcessPath
    if ($pwshExe) {
        Start-Process -FilePath $pwshExe -ArgumentList @('-STA', '-NoProfile', '-File', $PSCommandPath, '-Layout', $Layout) -Wait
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

# Reine GUI-Helfer (ohne WPF testbar, siehe test/*.Tests.ps1).
. (Join-Path $PSScriptRoot 'functions' 'ConvertFrom-ClipboardTable.ps1')
. (Join-Path $PSScriptRoot 'functions' 'ConvertFrom-ColumnList.ps1')
. (Join-Path $PSScriptRoot 'functions' 'ConvertTo-TableRows.ps1')
. (Join-Path $PSScriptRoot 'functions' 'ConvertFrom-MappingJson.ps1')
. (Join-Path $PSScriptRoot 'functions' 'ConvertTo-MappingJson.ps1')

# ---------------------------------------------------------------------------------------------------------------- #
# Zustand

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:TemplatePath = ''
$script:TemplateFields = [string[]]@()
$script:DataPath = ''
$script:DataDirty = $false
$script:Columns = [string[]]@()
$script:Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
$script:MappingSimple = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
$script:MappingExtended = [ordered]@{}
$script:MapFieldColumn = $null
$script:MapColumnColumn = $null
$script:RunProcess = $null
$script:TempDir = $null
$script:ButtonNames = @(
    'BtnBrowseTemplate', 'BtnFields', 'BtnBrowseData', 'BtnLoadData',
    'BtnBrowseMapping', 'BtnAutoMap', 'BtnPaste', 'BtnAddRow', 'BtnDelRow', 'BtnClear',
    'BtnNewTable', 'BtnAddCol', 'BtnRenameCol', 'BtnDelCol', 'BtnSaveTable',
    'BtnMapAddRow', 'BtnMapDelRow', 'BtnGridToJson', 'BtnJsonToGrid', 'BtnSaveMapping',
    'BtnBrowseOutput', 'BtnRun', 'BtnRefresh', 'BtnOpen', 'BtnOpenFolder'
)

# Themes (ADR 0009): Schlüssel der Window.Resources, Hell ist Default, nichts wird persistiert.
$script:ThemeKeys = @(
    'WindowBackground', 'PanelBackground', 'TextBrush', 'MutedBrush',
    'DropBackground', 'DropBorderBrush', 'InputBackground', 'InputForeground',
    'LogBackground', 'LogForeground', 'StatusBackground'
)
$script:Themes = @{
    Hell = @{
        WindowBackground = '#FFFFFFFF'; PanelBackground = '#FFF3F3F3'
        TextBrush = '#FF222222'; MutedBrush = '#FF666666'
        DropBackground = '#FFF6F6F6'; DropBorderBrush = '#FF999999'
        InputBackground = '#FFFFFFFF'; InputForeground = '#FF222222'
        LogBackground = '#FFFFFFFF'; LogForeground = '#FF222222'
        StatusBackground = '#FFE8E8E8'
    }
    Dunkel = @{
        WindowBackground = '#FF1E1E1E'; PanelBackground = '#FF2D2D30'
        TextBrush = '#FFEDEDED'; MutedBrush = '#FF9A9A9A'
        DropBackground = '#FF252526'; DropBorderBrush = '#FF555555'
        InputBackground = '#FF1E1E1E'; InputForeground = '#FFEDEDED'
        LogBackground = '#FF1E1E1E'; LogForeground = '#FFD4D4D4'
        StatusBackground = '#FF252526'
    }
}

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

function Set-RunStatus {
    <#
    .SYNOPSIS
        Setzt den Text der Lauf-Anzeige im Ausführen-Bereich (TxtRunStatus).
    #>
    [CmdletBinding()]
    param([string]$Text)
    $script:Ui.TxtRunStatus.Text = $Text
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

function Update-TableModel {
    <#
    .SYNOPSIS
        Setzt Spalten + Zeilen der Datentabelle atomar und aktualisiert alle abhängigen
        Anzeigen (DataGrid-Spalten, Spalten-ComboBox, Mapping-Spalten-ComboBox, Infozeile).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Columns,
        [AllowEmptyCollection()][object[]]$Rows = @()
    )
    $script:Columns = [string[]]$Columns
    $script:Rows.Clear()
    foreach ($row in $Rows) { $script:Rows.Add($row) }
    Rebuild-GridColumns
    $script:Ui.CmbColumn.ItemsSource = $script:Columns
    if ($script:Columns.Count -gt 0) { $script:Ui.CmbColumn.SelectedIndex = 0 }
    else { $script:Ui.CmbColumn.SelectedIndex = -1 }
    Update-MappingComboSources
    Update-TableInfo
}

function Rebuild-MappingColumns {
    <#
    .SYNOPSIS
        Baut die Spalten des Mapping-Grids (PDF-Feld → Spalte als ComboBoxen) neu auf.
    #>
    [CmdletBinding()]
    param()
    $grid = $script:Ui.GridMapping
    $grid.Columns.Clear()

    $colField = [System.Windows.Controls.DataGridComboBoxColumn]::new()
    $colField.Header = 'PDF-Feld'
    $bindField = [System.Windows.Data.Binding]::new('Field')
    $bindField.Mode = [System.Windows.Data.BindingMode]::TwoWay
    $colField.SelectedItemBinding = $bindField
    $colField.Width = [System.Windows.Controls.DataGridLength]::new(1, [System.Windows.Controls.DataGridLengthUnitType]::Star)
    $null = $grid.Columns.Add($colField)

    $colColumn = [System.Windows.Controls.DataGridComboBoxColumn]::new()
    $colColumn.Header = 'Spalte'
    $bindColumn = [System.Windows.Data.Binding]::new('Column')
    $bindColumn.Mode = [System.Windows.Data.BindingMode]::TwoWay
    $colColumn.SelectedItemBinding = $bindColumn
    $colColumn.Width = [System.Windows.Controls.DataGridLength]::new(1, [System.Windows.Controls.DataGridLengthUnitType]::Star)
    $null = $grid.Columns.Add($colColumn)

    $script:MapFieldColumn = $colField
    $script:MapColumnColumn = $colColumn
    Update-MappingComboSources
}

function Update-MappingComboSources {
    <#
    .SYNOPSIS
        Aktualisiert die Auswahllisten der Mapping-ComboBoxen (Vorlagen-Felder, Spalten).
    #>
    [CmdletBinding()]
    param()
    if ($script:MapFieldColumn) { $script:MapFieldColumn.ItemsSource = @($script:TemplateFields) }
    if ($script:MapColumnColumn) { $script:MapColumnColumn.ItemsSource = @('') + @($script:Columns) }
}

function Update-MappingInfo {
    <#
    .SYNOPSIS
        Aktualisiert die Infozeile unter dem Mapping-Grid (einfache/erweiterte Einträge).
    #>
    [CmdletBinding()]
    param()
    $extCount = @($script:MappingExtended.Keys).Count
    $text = '{0} einfache Einträge im Grid' -f $script:MappingSimple.Count
    if ($extCount -gt 0) { $text += (', {0} erweiterte Einträge (nur im JSON bearbeitbar)' -f $extCount) }
    $script:Ui.TxtMappingInfo.Text = $text
}

function Apply-Theme {
    <#
    .SYNOPSIS
        Wendet ein Theme an, indem die Window-Resource-Schlüssel neu belegt werden
        (ADR 0009: Hell/Dunkel, nicht persistiert).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][ValidateSet('Hell', 'Dunkel')][string]$Name)
    $converter = [System.Windows.Media.BrushConverter]::new()
    foreach ($key in $script:ThemeKeys) {
        $script:Ui.Window.Resources[$key] = $converter.ConvertFromString($script:Themes[$Name][$key])
    }
    $script:Ui.MenuThemeLight.IsChecked = ($Name -eq 'Hell')
    $script:Ui.MenuThemeDark.IsChecked = ($Name -eq 'Dunkel')
}

function Copy-ThemeTo {
    <#
    .SYNOPSIS
        Kopiert die aktuellen Theme-Ressourcen in ein Dialogfenster (damit Dialoge
        im gewählten Thema erscheinen).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][System.Windows.Window]$Target)
    foreach ($key in $script:ThemeKeys) { $Target.Resources[$key] = $script:Ui.Window.Resources[$key] }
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
# Dialoge (gui/dialogs/*.xaml, zur Laufzeit geparst wie das Hauptfenster)

function New-DialogWindow {
    <#
    .SYNOPSIS
        Lädt ein Dialog-XAML aus gui/dialogs/, setzt den Owner, kopiert das aktuelle Theme
        und gibt Fenster + FindName-Zuordnung zurück.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$File)
    $path = Join-Path $PSScriptRoot 'dialogs' $File
    $xaml = Get-Content -LiteralPath $path -Raw
    $win = [System.Windows.Window][Windows.Markup.XamlReader]::Parse($xaml)
    $win.Owner = $script:Ui.Window
    Copy-ThemeTo -Target $win
    $ui = @{}
    foreach ($m in [regex]::Matches($xaml, 'x:Name="([^"]+)"')) { $ui[$m.Groups[1].Value] = $win.FindName($m.Groups[1].Value) }
    return @{ Window = $win; Ui = $ui }
}

function Show-InputDialog {
    <#
    .SYNOPSIS
        Zeigt den allgemeinen Eingabedialog (ein Textfeld) und gibt den Text oder $null (Abbruch).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string]$Label,
        [string]$DefaultText = ''
    )
    $d = New-DialogWindow -File 'InputDialog.xaml'
    $d.Window.Title = $Title
    $d.Ui.TxtLabel.Text = $Label
    $d.Ui.TxtValue.Text = $DefaultText
    $d.Ui.BtnOk.Add_Click({ $d.Window.DialogResult = $true })
    $null = $d.Ui.TxtValue.Focus()
    $d.Ui.TxtValue.SelectAll()
    if ($d.Window.ShowDialog() -eq $true) { return $d.Ui.TxtValue.Text }
    return $null
}

function Show-NewTableDialog {
    <#
    .SYNOPSIS
        Zeigt den 'Neue Tabelle …'-Dialog und gibt @{ ColumnsText; EmptyRow } oder $null (Abbruch).
    #>
    [CmdletBinding()]
    param()
    $d = New-DialogWindow -File 'NewTableDialog.xaml'
    $d.Ui.BtnOk.Add_Click({ $d.Window.DialogResult = $true })
    if ($d.Window.ShowDialog() -eq $true) {
        return [pscustomobject]@{ ColumnsText = $d.Ui.TxtColumns.Text; EmptyRow = [bool]$d.Ui.ChkEmptyRow.IsChecked }
    }
    return $null
}

function Show-AboutDialog {
    <#
    .SYNOPSIS
        Zeigt den Über-Dialog (PoC-Status, Architektur-Hinweise, Lizenz).
    #>
    [CmdletBinding()]
    param()
    $d = New-DialogWindow -File 'AboutDialog.xaml'
    $d.Ui.TxtAbout.Text = @"
FillPDF-GUI — Proof of Concept (PowerShell 7 + WPF)

Start:  pwsh -STA -File gui\FillPdfGui.ps1

Die GUI ist eine dünne Schale um die CLI (ADR 0008, Erweiterung ADR 0009): Sie lädt iText nie
in ihrem eigenen Prozess (ADR 0004) — Feldnamen lesen, Datendateien lesen und der Fülllauf
laufen alle in pwsh-Kindprozessen. Der Kern (FillPdf.ps1, functions/) bleibt unverändert.

Design: docs\adr\0008-gui-design-and-wpf-poc.md, docs\adr\0009-gui-extension-manual-table-mapping-editor-themes.md
Plan:   docs\plans\gui-poc\plan.md

PowerShell: $($PSVersionTable.PSVersion)

iText (lib\) steht unter der AGPL v3 — bei Weitergabe die Lizenzbedingungen beachten.
Keine Netzwerkzugriffe, keine Telemetrie; Eingaben (PDF, CSV/XLSX, Mapping) werden als
untrusted behandelt.
"@
    $d.Ui.BtnOk.Add_Click({ $d.Window.DialogResult = $true })
    $null = $d.Window.ShowDialog()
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
    $script:TemplateFields = [string[]]$fields
    $script:Ui.LstFields.Items.Clear()
    foreach ($f in $fields) { $null = $script:Ui.LstFields.Items.Add($f) }
    Update-MappingComboSources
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
    Update-TableModel -Columns ([string[]]@($parsed[0].PSObject.Properties.Name)) -Rows $parsed
    $script:DataDirty = $false
}

function Load-MappingFile {
    <#
    .SYNOPSIS
        Lädt eine Mapping-JSON-Datei in das Bearbeitungsfeld und übernimmt sie ins Grid
        (JSON → Grid; erweiterte Specs bleiben im JSON erhalten).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)
    $script:Ui.TxtMappingJson.Text = Get-Content -LiteralPath $Path -Raw
    Set-FileLabel -Path $Path -ControlName 'TxtMapping'
    Sync-JsonToGrid
    Set-Status ('Mapping geladen: ' + [System.IO.Path]::GetFileName($Path))
}

function New-AutoMapping {
    <#
    .SYNOPSIS
        Erzeugt ein Mapping, das jedes Vorlagenfeld auf die gleichnamige Spalte abbildet —
        als Grid-Einträge (ADR 0009), die anschließend per Grid → JSON ins JSON-Feld wandern.
    #>
    [CmdletBinding()]
    param()
    $fields = @(Read-TemplateFields)
    if ($fields.Count -eq 0) { throw 'the template has no AcroForm fields' }
    $script:MappingSimple.Clear()
    foreach ($f in $fields) { $script:MappingSimple.Add([pscustomobject]@{ Field = $f; Column = $f }) }
    Update-MappingInfo
    Sync-GridToJson
    Set-Status ('Auto-Mapping mit ' + $fields.Count + ' Feld(er) im Grid erzeugt. Spaltennamen in der Tabelle anpassen, falls nötig.')
}

function Sync-GridToJson {
    <#
    .SYNOPSIS
        Übernimmt die einfachen Grid-Einträge (+ die erhaltenen erweiterten Specs) ins
        Mapping-JSON-Feld (Richtung 'Grid → JSON').
    #>
    [CmdletBinding()]
    param()
    try {
        $script:Ui.TxtMappingJson.Text = ConvertTo-MappingJson -Simple @($script:MappingSimple) -Extended $script:MappingExtended
        Set-Status 'Grid ins JSON übernommen.'
    }
    catch {
        Add-Log ('Fehler: ' + $_.Exception.Message)
        Set-Status 'Grid → JSON fehlgeschlagen — siehe Protokoll.'
    }
}

function Sync-JsonToGrid {
    <#
    .SYNOPSIS
        Parst das Mapping-JSON-Feld und füllt das Grid (Richtung 'JSON → Grid'). Erweiterte
    .DESCRIPTION
        String-Werte landen als Grid-Zeilen; Objekt-Werte (erweiterte Specs, ADR 0007) werden
        in $script:MappingExtended aufbewahrt und bleiben im JSON bearbeitbar (Anzeige in
        TxtMappingInfo).
    #>
    [CmdletBinding()]
    param()
    $text = $script:Ui.TxtMappingJson.Text.Trim()
    if (-not $text) { Set-Status 'Das JSON-Feld ist leer — nichts zu übernehmen.'; return }
    try {
        $parsed = ConvertFrom-MappingJson -JsonText $text
    }
    catch {
        Add-Log ('Fehler: ' + $_.Exception.Message)
        Set-Status 'JSON → Grid fehlgeschlagen — siehe Protokoll.'
        return
    }
    $script:MappingExtended = $parsed.Extended
    $script:MappingSimple.Clear()
    foreach ($e in $parsed.Simple) { $script:MappingSimple.Add([pscustomobject]@{ Field = $e.Field; Column = $e.Column }) }
    Update-MappingInfo
    Set-Status ('JSON ins Grid übernommen: {0} einfache Einträge.' -f $parsed.Simple.Count)
}

# ---------------------------------------------------------------------------------------------------------------- #
# Tabellen-Operationen (manuelles Erstellen/Erweitern, ADR 0009)

function New-TableFromDialog {
    <#
    .SYNOPSIS
        "Neue Tabelle …": Spaltennamen aus dem Dialog übernehmen und eine leere Tabelle aufbauen.
    #>
    [CmdletBinding()]
    param()
    $dlg = Show-NewTableDialog
    if ($null -eq $dlg) { return }
    $cols = ConvertFrom-ColumnList -Text $dlg.ColumnsText
    if ($cols.Count -eq 0) { Set-Status 'Keine Spaltennamen angegeben — Tabelle nicht erstellt.'; return }
    $rows = @()
    if ($dlg.EmptyRow) {
        $hash = [ordered]@{}
        foreach ($c in $cols) { $hash[$c] = '' }
        $rows = @([pscustomobject]$hash)
    }
    $script:DataPath = ''
    $script:Ui.TxtData.Text = '(manuell erstellte Tabelle)'
    Update-TableModel -Columns $cols -Rows $rows
    $script:DataDirty = $true
    Set-Status ("Neue Tabelle mit {0} Spalte(n) erstellt — Zeilen über 'Zeile +' anlegen." -f $cols.Count)
}

function Add-TableColumn {
    <#
    .SYNOPSIS
        Fügt der aktuellen Tabelle eine neue (leere) Spalte hinzu.
    #>
    [CmdletBinding()]
    param()
    if ($script:Columns.Count -eq 0 -and $script:Rows.Count -eq 0) {
        Set-Status "Lege zuerst über 'Neue Tabelle …' oder eine Datendatei Spalten an."
        return
    }
    $name = Show-InputDialog -Title 'Spalte hinzufügen' -Label 'Name der neuen Spalte:'
    if ($null -eq $name) { return }
    $cols = ConvertFrom-ColumnList -Text $name -ExistingColumns $script:Columns
    if ($cols.Count -eq 0) { Set-Status 'Der Spaltenname darf nicht leer sein.'; return }
    $newColumns = @($script:Columns) + $cols
    $newRows = @(ConvertTo-TableRows -Columns $newColumns -Rows @($script:Rows))
    Update-TableModel -Columns $newColumns -Rows $newRows
    $script:DataDirty = $true
    Set-Status ("Spalte '{0}' hinzugefügt." -f $cols[0])
}

function Rename-TableColumn {
    <#
    .SYNOPSIS
        Benennt die in der Spalten-ComboBox gewählte Spalte um (Zellwerte bleiben erhalten,
        Mapping-Einträge auf die alte Spalte werden mitgezogen).
    #>
    [CmdletBinding()]
    param()
    $old = [string]$script:Ui.CmbColumn.SelectedItem
    if (-not $old) { Set-Status 'Bitte zuerst eine Spalte in der Liste wählen.'; return }
    $name = Show-InputDialog -Title 'Spalte umbenennen' -Label "Neuer Name für Spalte '$old':" -DefaultText $old
    if ($null -eq $name) { return }
    $others = @($script:Columns | Where-Object { $_ -ne $old })
    $cols = ConvertFrom-ColumnList -Text $name -ExistingColumns $others
    if ($cols.Count -eq 0) { Set-Status 'Der Spaltenname darf nicht leer sein.'; return }
    $new = $cols[0]
    if ($new -eq $old) { Set-Status 'Der Name hat sich nicht geändert.'; return }
    $newColumns = [string[]]@($script:Columns | ForEach-Object { if ($_ -eq $old) { $new } else { $_ } })
    $newRows = @(ConvertTo-TableRows -Columns $newColumns -Rows @($script:Rows) -Rename @{ $new = $old })
    Update-TableModel -Columns $newColumns -Rows $newRows
    foreach ($e in $script:MappingSimple) { if ($e.Column -eq $old) { $e.Column = $new } }
    $script:DataDirty = $true
    Set-Status ("Spalte '{0}' in '{1}' umbenannt." -f $old, $new)
}

function Delete-TableColumn {
    <#
    .SYNOPSIS
        Löscht die in der Spalten-ComboBox gewählte Spalte samt Zellwerten (mit Bestätigung);
        Mapping-Einträge auf die Spalte werden entfernt.
    #>
    [CmdletBinding()]
    param()
    $old = [string]$script:Ui.CmbColumn.SelectedItem
    if (-not $old) { Set-Status 'Bitte zuerst eine Spalte in der Liste wählen.'; return }
    $answer = [System.Windows.MessageBox]::Show(
        $script:Ui.Window,
        "Spalte '$old' inklusive aller Zellwerte löschen?",
        'Spalte löschen',
        [System.Windows.MessageBoxButton]::YesNo,
        [System.Windows.MessageBoxImage]::Question)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }
    $newColumns = [string[]]@($script:Columns | Where-Object { $_ -ne $old })
    $newRows = @(ConvertTo-TableRows -Columns $newColumns -Rows @($script:Rows))
    $removed = @($script:MappingSimple | Where-Object { $_.Column -eq $old })
    foreach ($e in $removed) { $null = $script:MappingSimple.Remove($e) }
    Update-TableModel -Columns $newColumns -Rows $newRows
    Update-MappingInfo
    $script:DataDirty = $true
    Set-Status ("Spalte '{0}' gelöscht{1}." -f $old, $(if ($removed.Count -gt 0) { ", {0} Mapping-Eintrag(e) entfernt" -f $removed.Count } else { '' }))
}

function Save-TableAsCsv {
    <#
    .SYNOPSIS
        Speichert die aktuelle Tabelle als semikolongetrennte CSV (UTF-8) und macht die
        Datei anschließend zur unbearbeiteten Datendatei (1:1 als -Data durchgereicht).
    #>
    [CmdletBinding()]
    param()
    if ($script:Rows.Count -eq 0 -or $script:Columns.Count -eq 0) {
        Set-Status 'Die Tabelle ist leer — nichts zu speichern.'
        return
    }
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter = 'Semikolon-CSV (*.csv)|*.csv'
    $dlg.FileName = 'data.csv'
    if ($dlg.ShowDialog($script:Ui.Window) -eq $true) {
        $script:Rows | Select-Object -Property $script:Columns |
            ConvertTo-Csv -Delimiter ';' -NoTypeInformation |
            Set-Content -LiteralPath $dlg.FileName -Encoding utf8
        $script:DataPath = $dlg.FileName
        $script:DataDirty = $false
        Set-FileLabel -Path $script:DataPath -ControlName 'TxtData'
        Set-Status ('Tabelle gespeichert: ' + $dlg.FileName)
    }
}

function Save-MappingAsJson {
    <#
    .SYNOPSIS
        Speichert den Inhalt des Mapping-JSON-Felds als .json-Datei (nach Validierung).
    #>
    [CmdletBinding()]
    param()
    $text = $script:Ui.TxtMappingJson.Text.Trim()
    if (-not $text) { Set-Status 'Das Mapping-JSON ist leer — nichts zu speichern.'; return }
    try { [void]($text | ConvertFrom-Json) }
    catch { Set-Status 'Das Mapping ist kein gültiges JSON — nicht gespeichert.'; return }
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter = 'Mapping (*.json)|*.json'
    $dlg.FileName = 'mapping.json'
    if ($dlg.ShowDialog($script:Ui.Window) -eq $true) {
        Set-Content -LiteralPath $dlg.FileName -Value $text -Encoding utf8
        Set-FileLabel -Path $dlg.FileName -ControlName 'TxtMapping'
        Set-Status ('Mapping gespeichert: ' + $dlg.FileName)
    }
}

function Invoke-PasteFromClipboard {
    <#
    .SYNOPSIS
        TSV aus der Zwischenablage in die Tabelle übernehmen (gleiche Kopfzeile → anhängen,
        sonst ersetzen). Wird vom Button und vom Ctrl+V-Shortcut gerufen.
    #>
    [CmdletBinding()]
    param()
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
            Update-TableModel -Columns ([string[]]@($table.Columns)) -Rows @($table.Rows)
            Set-Status ('Tabelle ersetzt: {0} Zeile(n), {1} Spalte(n).' -f $table.Rows.Count, $script:Columns.Count)
        }
        $script:DataDirty = $true
        Update-TableInfo
    }
    catch {
        Add-Log ('Fehler beim Einfügen: ' + $_.Exception.Message)
        Set-Status 'Einfügen fehlgeschlagen — siehe Protokoll.'
    }
}

function Invoke-DeleteSelectedRows {
    <#
    .SYNOPSIS
        Löscht die ausgewählten Zeilen der Datentabelle. Wird vom Button und vom
        Entf-Shortcut gerufen.
    #>
    [CmdletBinding()]
    param()
    $selected = @($script:Ui.GridData.SelectedItems)
    if ($selected.Count -eq 0) { Set-Status 'Keine Zeile ausgewählt.'; return }
    foreach ($item in $selected) { $null = $script:Rows.Remove($item) }
    $script:DataDirty = $true
    Update-TableInfo
    Set-Status ('{0} Zeile(n) gelöscht.' -f $selected.Count)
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
        Set-RunStatus 'Keine Vorlage gewählt.'
        return
    }
    $mappingText = $script:Ui.TxtMappingJson.Text.Trim()
    if (-not $mappingText) {
        Set-Status 'Bitte zuerst ein Mapping laden oder Auto-Mapping erzeugen.'
        Set-RunStatus 'Kein Mapping vorhanden.'
        return
    }
    try { [void]($mappingText | ConvertFrom-Json) }
    catch { Set-Status 'Das Mapping ist kein gültiges JSON.'; Set-RunStatus 'Mapping-JSON ungültig.'; return }

    $outputDir = $script:Ui.TxtOutputDir.Text.Trim()
    if (-not $outputDir) {
        $outputDir = Join-Path $script:RepoRoot 'out'
        $script:Ui.TxtOutputDir.Text = $outputDir
    }

    $useTable = -not ($script:DataPath -and -not $script:DataDirty)
    if ($useTable) {
        if ($script:Rows.Count -eq 0) { Set-Status 'Keine Daten: Datendatei laden oder Tabelle befüllen.'; Set-RunStatus 'Keine Daten.'; return }
        if ($script:Columns.Count -eq 0) { Set-Status 'Keine Spalten in der Tabelle.'; Set-RunStatus 'Keine Spalten.'; return }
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
                Set-RunStatus ('Fertig — Exitcode {0}.' -f $code)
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
        Set-RunStatus 'Lauf gestartet …'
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
        $s.Background = $script:Ui.Window.Resources['DropBackground']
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
        $s.Background = $script:Ui.Window.Resources['DropBackground']
        $e.Handled = $true
    })
}

# ---------------------------------------------------------------------------------------------------------------- #
# XAML laden und Steuerelemente verknüpfen

$xaml = Get-Content -LiteralPath $script:LayoutPath -Raw
$window = [System.Windows.Window][Windows.Markup.XamlReader]::Parse($xaml)

$script:Ui = @{ Window = $window }
foreach ($name in @(
    'MainMenu', 'MenuThemeLight', 'MenuThemeDark', 'MenuAbout',
    'DropTemplate', 'BtnBrowseTemplate', 'TxtTemplate', 'BtnFields', 'LstFields',
    'DropData', 'BtnBrowseData', 'TxtData', 'TxtEncoding', 'BtnLoadData',
    'DropMapping', 'BtnBrowseMapping', 'TxtMapping', 'BtnAutoMap', 'TxtMappingJson',
    'GridMapping', 'BtnMapAddRow', 'BtnMapDelRow', 'BtnGridToJson', 'BtnJsonToGrid',
    'BtnSaveMapping', 'TxtMappingInfo',
    'GridData', 'BtnNewTable', 'BtnPaste', 'BtnAddRow', 'BtnDelRow', 'BtnClear', 'BtnSaveTable',
    'CmbColumn', 'BtnAddCol', 'BtnRenameCol', 'BtnDelCol', 'TxtTableInfo',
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

$script:Ui.BtnPaste.Add_Click({ Invoke-PasteFromClipboard })

$script:Ui.BtnAddRow.Add_Click({
    if ($script:Columns.Count -eq 0) {
        Set-Status "Zuerst 'Neue Tabelle …' öffnen, eine Datendatei laden oder aus der Zwischenablage einfügen (liefert die Spalten)."
        return
    }
    $hash = [ordered]@{}
    foreach ($col in $script:Columns) { $hash[$col] = '' }
    $script:Rows.Add([pscustomobject]$hash)
    $script:DataDirty = $true
    Update-TableInfo
    Set-Status 'Leere Zeile hinzugefügt.'
})

$script:Ui.BtnDelRow.Add_Click({ Invoke-DeleteSelectedRows })

$script:Ui.BtnClear.Add_Click({
    Update-TableModel -Columns @() -Rows @()
    $script:DataDirty = $true
    Set-Status 'Tabelle geleert.'
})

# --- Tabelle manuell erstellen / Spalten verwalten (ADR 0009) ---

$script:Ui.BtnNewTable.Add_Click({ New-TableFromDialog })

$script:Ui.BtnAddCol.Add_Click({ Add-TableColumn })

$script:Ui.BtnRenameCol.Add_Click({ Rename-TableColumn })

$script:Ui.BtnDelCol.Add_Click({ Delete-TableColumn })

$script:Ui.BtnSaveTable.Add_Click({ Save-TableAsCsv })

# --- Mapping-Grid ↔ JSON (ADR 0009) ---

$script:Ui.BtnMapAddRow.Add_Click({
    $used = @($script:MappingSimple | ForEach-Object { $_.Field })
    $free = @($script:TemplateFields | Where-Object { $used -notcontains $_ })
    $field = if ($free.Count -gt 0) { $free[0] } else { '' }
    $script:MappingSimple.Add([pscustomobject]@{ Field = $field; Column = '' })
    Update-MappingInfo
    Set-Status 'Zeile im Mapping-Grid hinzugefügt.'
})

$script:Ui.BtnMapDelRow.Add_Click({
    $selected = @($script:Ui.GridMapping.SelectedItems)
    if ($selected.Count -eq 0) { Set-Status 'Keine Mapping-Zeile ausgewählt.'; return }
    foreach ($item in $selected) { $null = $script:MappingSimple.Remove($item) }
    Update-MappingInfo
    Set-Status ('{0} Mapping-Zeile(n) gelöscht.' -f $selected.Count)
})

$script:Ui.BtnGridToJson.Add_Click({ Sync-GridToJson })
$script:Ui.BtnJsonToGrid.Add_Click({ Sync-JsonToGrid })
$script:Ui.BtnSaveMapping.Add_Click({ Save-MappingAsJson })

# --- Menü: Thema + Über (ADR 0009) ---

$script:Ui.MenuThemeLight.Add_Click({ Apply-Theme -Name 'Hell'; Set-Status 'Thema: Hell.' })
$script:Ui.MenuThemeDark.Add_Click({ Apply-Theme -Name 'Dunkel'; Set-Status 'Thema: Dunkel.' })
$script:Ui.MenuAbout.Add_Click({ Show-AboutDialog })

# --- Fehlende PoC-Wiring: Zelleditierung markiert die Tabelle als dirty (sonst würde der
# --- Lauf die unbearbeitete Datei statt der Tabelle übergeben), plus Shortcuts ---

$script:Ui.GridData.Add_CellEditEnding({
    if (-not $script:DataDirty) {
        Set-Status 'Zelle bearbeitet — beim Lauf wird die Tabelle als CSV übergeben (nicht die Datendatei).'
    }
    $script:DataDirty = $true
})

$window.Add_KeyDown({
    param($s, $e)
    $focused = [System.Windows.Input.Keyboard]::FocusedElement
    if ($e.Key -eq [System.Windows.Input.Key]::V -and
        [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control -and
        $focused -isnot [System.Windows.Controls.Primitives.TextBoxBase]) {
        $e.Handled = $true
        Invoke-PasteFromClipboard
    }
    elseif ($e.Key -eq [System.Windows.Input.Key]::Delete -and $focused -is [System.Windows.Controls.DataGrid]) {
        $e.Handled = $true
        Invoke-DeleteSelectedRows
    }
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
$script:Ui.GridMapping.ItemsSource = $script:MappingSimple
Rebuild-MappingColumns
Update-TableModel -Columns @() -Rows @()
Update-MappingInfo
Apply-Theme -Name 'Hell'
$script:Ui.TxtOutputDir.Text = Join-Path $script:RepoRoot 'out'
Set-FileLabel -Path '' -ControlName 'TxtTemplate'
Set-FileLabel -Path '' -ControlName 'TxtData'
$script:Ui.TxtMapping.Text = '(kein Mapping geladen)'
Set-Status 'Bereit. Vorlage per Drag & Drop oder Dialog wählen.'
$null = $window.ShowDialog()
