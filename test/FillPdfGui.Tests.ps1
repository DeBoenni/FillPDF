#Requires -Version 7.0

Describe 'FillPdfGui (statischer Wiring-Check, läuft ohne WPF)' {

    BeforeAll {
        # ADR 0009: sichert ab, dass jedes benannte Steuerelement im XAML in FillPdfGui.ps1
        # referenziert und verdrahtet ist (kein Button ohne Funktion mehr).
        $script:guiDir = Join-Path $PSScriptRoot '..' 'gui'
        $script:guiScript = Join-Path $script:guiDir 'FillPdfGui.ps1'
        $script:guiXaml = Join-Path $script:guiDir 'FillPdfGui.xaml'
        $script:ps1 = Get-Content -LiteralPath $script:guiScript -Raw

        function Get-XamlNames {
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

        $script:xamlControls = @(Get-XamlNames -Path $script:guiXaml)
        $script:xamlNames = [string[]]@($script:xamlControls | ForEach-Object { $_.Name })

        # FindName-Liste aus dem ps1 extrahieren (mehrzeilig -> (?s); Pattern single-quoted, damit $name nicht expandiert)
        if ($script:ps1 -match '(?s)foreach \(\$name in @\((.*?)\)\) \{' ) {
            $script:findNames = [string[]]@([regex]::Matches($matches[1], "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        }
        else {
            $script:findNames = @()
        }
    }

    It 'das Haupt-XAML ist wohlgeformtes XML' {
        { [xml](Get-Content -LiteralPath $script:guiXaml -Raw) } | Should -Not -Throw
    }

    It 'die Dialog-XAMLs sind wohlgeformtes XML' {
        foreach ($f in @('NewTableDialog.xaml', 'InputDialog.xaml', 'AboutDialog.xaml')) {
            $path = Join-Path $script:guiDir 'dialogs' $f
            $path | Should -Exist
            { [xml](Get-Content -LiteralPath $path -Raw) } | Should -Not -Throw
        }
    }

    It 'jeder x:Name im Haupt-XAML wird im ps1 referenziert' {
        foreach ($name in $script:xamlNames) {
            $script:ps1 | Should -Match ([regex]::Escape($name)) -Because "Steuerelement '$name' fehlt im ps1"
        }
    }

    It 'die FindName-Liste im ps1 deckt genau die x:Name des XAML ab (keine Tippfehler, keine Orphans)' {
        # als Mengen vergleichen (Sort-Object), die Reihenfolge ist egal
        ($script:findNames | Sort-Object) | Should -Be ($script:xamlNames | Sort-Object)
    }

    It 'jeder benannte Button und jedes MenuItem hat einen Add_*-Handler im ps1' {
        $buttons = @($script:xamlControls | Where-Object { $_.Element -in @('Button', 'MenuItem') })
        $buttons.Count | Should -BeGreaterThan 15
        foreach ($b in $buttons) {
            $script:ps1 | Should -Match ('\$script:Ui\.' + [regex]::Escape($b.Name) + '\.Add_') -Because "Button/MenuItem '$($b.Name)' hat keinen Handler"
        }
    }

    It 'die Theme-Schlüssel im ps1 decken genau die Resource-Keys des XAML ab' {
        if ($script:ps1 -match '(?s)\$script:ThemeKeys = @\((.*?)\)' ) {
            $themeKeys = [string[]]@([regex]::Matches($matches[1], "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        }
        else {
            $themeKeys = @()
        }
        $xamlKeys = [string[]]@(Get-XamlResourceKeys -Path $script:guiXaml)
        ($themeKeys | Sort-Object) | Should -Be ($xamlKeys | Sort-Object)
    }

    It 'die Steuerelement-Namen der Dialoge werden im ps1 angesteuert (BtnCancel ausgenommen: IsCancel im XAML)' {
        foreach ($f in @('NewTableDialog.xaml', 'InputDialog.xaml', 'AboutDialog.xaml')) {
            foreach ($c in @(Get-XamlNames -Path (Join-Path $script:guiDir 'dialogs' $f))) {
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
}
