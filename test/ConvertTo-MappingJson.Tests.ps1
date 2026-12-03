#Requires -Version 7.0

Describe 'ConvertTo-MappingJson' {

    BeforeAll {
        # GUI-Helfer (ADR 0009): Grid-Einträge (+ erhaltene erweiterte Specs) -> Mapping-JSON. Läuft ohne WPF.
        . (Join-Path $PSScriptRoot '..' 'gui' 'functions' 'ConvertTo-MappingJson.ps1')
        . (Join-Path $PSScriptRoot '..' 'gui' 'functions' 'ConvertFrom-MappingJson.ps1')
    }

    It 'erzeugt aus einfachen Einträgen ein JSON-Objekt mit String-Werten' {
        $simple = @(
            [pscustomobject]@{ Field = 'Textfeld 1'; Column = 'Textfeld 1' }
            [pscustomobject]@{ Field = 'Markierfeld 1'; Column = 'aktiv' }
        )

        $json = ConvertTo-MappingJson -Simple $simple
        $parsed = $json | ConvertFrom-Json

        $parsed.'Textfeld 1' | Should -Be 'Textfeld 1'
        $parsed.'Markierfeld 1' | Should -Be 'aktiv'
    }

    It 'hängt erhaltene erweiterte Specs unverändert an' {
        $simple = @([pscustomobject]@{ Field = 'A'; Column = 'A' })
        $extended = [ordered]@{ B = [pscustomobject]@{ variable = 'SchoolName' } }

        $json = ConvertTo-MappingJson -Simple $simple -Extended $extended
        $parsed = $json | ConvertFrom-Json

        $parsed.A | Should -Be 'A'
        $parsed.B.variable | Should -Be 'SchoolName'
    }

    It 'lässt bei Feld-Konflikt das Grid (Simple) gewinnen und den erweiterten Eintrag weg' {
        $simple = @([pscustomobject]@{ Field = 'A'; Column = 'neu' })
        $extended = [ordered]@{ A = [pscustomobject]@{ value = 'alt' } }

        $json = ConvertTo-MappingJson -Simple $simple -Extended $extended
        $parsed = $json | ConvertFrom-Json

        $parsed.A | Should -Be 'neu'
        $parsed.PSObject.Properties.Name | Should -Be @('A')
    }

    It 'wirft bei doppeltem Feldnamen innerhalb von Simple' {
        $simple = @(
            [pscustomobject]@{ Field = 'A'; Column = 'x' }
            [pscustomobject]@{ Field = 'A'; Column = 'y' }
        )

        { ConvertTo-MappingJson -Simple $simple } | Should -Throw -ExpectedMessage '*doppelt*'
    }

    It 'wirft bei leerem Feldnamen' {
        $simple = @([pscustomobject]@{ Field = ''; Column = 'x' })

        { ConvertTo-MappingJson -Simple $simple } | Should -Throw -ExpectedMessage '*Feldname*'
    }

    It 'wirft bei leerer Spalte und nennt das Feld' {
        $simple = @([pscustomobject]@{ Field = 'Textfeld 1'; Column = '' })

        { ConvertTo-MappingJson -Simple $simple } | Should -Throw -ExpectedMessage '*Textfeld 1*'
    }

    It 'rund-trip: Simple + Extended -> JSON -> ConvertFrom-MappingJson liefert dieselben Einträge' {
        $simple = @(
            [pscustomobject]@{ Field = 'A'; Column = 'spalte a' }
            [pscustomobject]@{ Field = 'B'; Column = 'B' }
        )
        $extended = [ordered]@{ C = [pscustomobject]@{ column = 'D'; dateFormat = 'dd.MM.yyyy' } }

        $back = ConvertFrom-MappingJson -JsonText (ConvertTo-MappingJson -Simple $simple -Extended $extended)

        $back.Simple.Count | Should -Be 2
        $back.Simple[0].Field | Should -Be 'A'
        $back.Simple[0].Column | Should -Be 'spalte a'
        $back.Extended.Count | Should -Be 1
        $back.Extended['C'].dateFormat | Should -Be 'dd.MM.yyyy'
    }

    It 'erzeugt bei keinen Einträgen ein leeres Objekt' {
        ConvertTo-MappingJson | ConvertFrom-Json | Should -BeOfType [pscustomobject]
        @((ConvertTo-MappingJson | ConvertFrom-Json).PSObject.Properties).Count | Should -Be 0
    }
}
