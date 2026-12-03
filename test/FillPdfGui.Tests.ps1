#Requires -Version 7.0

Describe 'FillPdfGui (statischer Wiring-Check, läuft ohne WPF)' {

    BeforeAll {
        # ADR 0009/0010: sichert ab, dass jedes Layout-XAML in gui/ dieselbe x:Name-
        # Steuerelementmenge liefert (Vertrag, den FillPdfGui.ps1 verdrahtet) und dass jedes
        # benannte Steuerelement im ps1 referenziert und verdrahtet ist (kein Button ohne Funktion).
        $script:guiDir = Join-Path $PSScriptRoot '..' 'gui'
        $script:guiScript = Join-Path $script:guiDir 'FillPdfGui.ps1'
        $script:ps1 = Get-Content -LiteralPath $script:guiScript -Raw

        function Get-XamlControls {
            param([string]$Path)
            $doc = [xml](Get-Content -LiteralPath $Path -Raw)
            $xns = 'http://schemas.microsoft.com/winfx/2006/xaml'
            $result = @()
            foreach ($node in $doc.SelectNodes('//*')) {
                if ($node.LocalName -eq 'Window') { continue }   # Root-Window trägt x:Name="MainWindow"/"Dialog"
                foreach ($attr in $node.Attributes) {
                    if ($attr.LocalName -eq 'Name' -and $attr.NamespaceURI -eq $xns) {
                        $result += [pscustomobject]@{ Name = $attr.Value; Element = $node.LocalName }
                    }
                }
            }
            return $result
        }

        function Get-XamlResourceKeys {
            param([string]$Path)
            $doc = [xml](Get-Content -LiteralPath $Path -Raw)
            $xns = 'http://schemas.microsoft.com/winfx/2006/xaml'
            $keys = @()
            foreach ($node in $doc.SelectNodes('//*[local-name()="Window.Resources"]/*')) {
                foreach ($attr in $node.Attributes) {
                    if ($attr.LocalName -eq 'Key' -and $attr.NamespaceURI -eq $xns) { $keys += $attr.Value }
                }
            }
            return $keys
        }

        # alle Layout-Varianten (ADR 0010): *.xaml direkt in gui/
        $script:layoutFiles = @(Get-ChildItem -LiteralPath $script:guiDir -Filter '*.xaml' -File | Sort-Object Name)
        $script:layoutControls = @{}
        foreach ($f in $script:layoutFiles) {
            $script:layoutControls[$f.Name] = @(Get-XamlControls -Path $f.FullName)
        }

        # FindName-Liste aus dem ps1 extrahieren (mehrzeilig -> (?s); Pattern single-quoted, damit $name nicht expandiert)
        if ($script:ps1 -match '(?s)foreach \(\$name in @\((.*?)\)\) \{' ) {
            $script:findNames = [string[]]@([regex]::Matches($matches[1], "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        }
        else {
            $script:findNames = @()
        }

        # ThemeKeys aus dem ps1 extrahieren
        if ($script:ps1 -match '(?s)\$script:ThemeKeys = @\((.*?)\)' ) {
            $script:themeKeys = [string[]]@([regex]::Matches($matches[1], "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        }
        else {
            $script:themeKeys = @()
        }
    }

    It 'es gibt mindestens ein Layout-XAML direkt in gui/' {
        $script:layoutFiles.Count | Should -BeGreaterThan 0
        ($script:layoutFiles.Name) | Should -Contain 'FillPdfGui.xaml'
    }

    It 'jedes Layout-XAML ist wohlgeformtes XML' {
        foreach ($f in $script:layoutFiles) {
            { [xml](Get-Content -LiteralPath $f.FullName -Raw) } | Should -Not -Throw -Because "$($f.Name) ist kein wohlgeformtes XML"
        }
    }

    It 'alle Layouts liefern genau dieselbe x:Name-Menge wie die FindName-Liste im ps1 (Vertrag, ADR 0010)' {
        ($script:findNames | Sort-Object) | Should -Be (($script:layoutControls[$script:layoutFiles[0].Name] | ForEach-Object Name | Sort-Object)) -Because 'FindName-Liste weicht vom ersten Layout ab'
        foreach ($f in $script:layoutFiles) {
            $names = [string[]]@($script:layoutControls[$f.Name] | ForEach-Object { $_.Name })
            ($names | Sort-Object) | Should -Be ($script:findNames | Sort-Object) -Because "Layout $($f.Name) hat eine abweichende x:Name-Menge"
        }
    }

    It 'jeder x:Name aus den Layouts wird im ps1 referenziert' {
        $allNames = [string[]]@($script:layoutControls.Values | ForEach-Object { $_.Name } | Sort-Object -Unique)
        foreach ($name in $allNames) {
            $script:ps1 | Should -Match ([regex]::Escape($name)) -Because "Steuerelement '$name' fehlt im ps1"
        }
    }

    It 'jeder benannte Button und jedes MenuItem in jedem Layout hat einen Add_*-Handler im ps1' {
        foreach ($f in $script:layoutFiles) {
            $buttons = @($script:layoutControls[$f.Name] | Where-Object { $_.Element -in @('Button', 'MenuItem') })
            $buttons.Count | Should -BeGreaterThan 15 -Because "Layout $($f.Name) hat zu wenige Buttons"
            foreach ($b in $buttons) {
                $script:ps1 | Should -Match ('\$script:Ui\.' + [regex]::Escape($b.Name) + '\.Add_') -Because "Button/MenuItem '$($b.Name)' in $($f.Name) hat keinen Handler"
            }
        }
    }

    It 'die Theme-Schlüssel im ps1 decken in jedem Layout genau die Resource-Keys des XAML ab' {
        foreach ($f in $script:layoutFiles) {
            $xamlKeys = [string[]]@(Get-XamlResourceKeys -Path $f.FullName)
            ($script:themeKeys | Sort-Object) | Should -Be ($xamlKeys | Sort-Object) -Because "Theme-Keys in $($f.Name) stimmen nicht"
        }
    }

    It 'die Steuerelement-Namen der Dialoge werden im ps1 angesteuert (BtnCancel ausgenommen: IsCancel im XAML)' {
        foreach ($f in @('NewTableDialog.xaml', 'InputDialog.xaml', 'AboutDialog.xaml')) {
            $path = Join-Path $script:guiDir 'dialogs' $f
            $path | Should -Exist
            { [xml](Get-Content -LiteralPath $path -Raw) } | Should -Not -Throw
            foreach ($c in @(Get-XamlControls -Path $path)) {
                if ($c.Name -eq 'BtnCancel') { continue }   # Abbrechen läuft über IsCancel im XAML
                $script:ps1 | Should -Match ([regex]::Escape($c.Name)) -Because "Dialog-Steuerelement '$($c.Name)' aus $f fehlt im ps1"
            }
        }
    }

    It 'das ps1 parst fehlerfrei (AST)' {
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($script:guiScript, [ref]$null, [ref]$errors)
        @($errors).Count | Should -Be 0
    }

    It 'das ps1 bietet den -Layout-Parameter mit Default FillPdfGui.xaml und validiert den Dateinamen' {
        # Patterns single-quoted, damit $Layout nicht expandiert wird
        $script:ps1 | Should -Match '\[string\]\$Layout = ''FillPdfGui\.xaml'''
        $script:ps1 | Should -Match 'ValidatePattern'
        $script:ps1 | Should -Match '''-Layout'', \$Layout'   # STA-Relaunch reicht -Layout durch
    }
}
