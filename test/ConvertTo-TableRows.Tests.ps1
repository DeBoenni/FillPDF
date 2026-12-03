#Requires -Version 7.0

Describe 'ConvertTo-TableRows' {

    BeforeAll {
        # GUI-Helfer (ADR 0009): Zeilenobjekte auf eine neue Spaltenmenge umschlüsseln. Läuft ohne WPF.
        . (Join-Path $PSScriptRoot '..' 'gui' 'functions' 'ConvertTo-TableRows.ps1')
    }

    It 'behält Werte geteiltes Spalten bei und füllt neue Spalten mit leeren Zeichenketten' {
        $rows = @(
            [pscustomobject]@{ A = '1'; B = '2' }
            [pscustomobject]@{ A = '3'; B = '4' }
        )

        $out = @(ConvertTo-TableRows -Columns @('B', 'C') -Rows $rows)

        $out.Count | Should -Be 2
        $out[0].PSObject.Properties.Name | Should -Be @('B', 'C')
        $out[0].B | Should -Be '2'
        $out[0].C | Should -Be ''
        $out[1].B | Should -Be '4'
    }

    It 'lässt entfernte Spalten weg' {
        $rows = @([pscustomobject]@{ A = '1'; B = '2' })

        $out = @(ConvertTo-TableRows -Columns @('A') -Rows $rows)

        $out[0].PSObject.Properties.Name | Should -Be @('A')
        $out[0].A | Should -Be '1'
    }

    It 'funktioniert mit umbenannten Spalten (alter Name wird verworfen)' {
        $rows = @([pscustomobject]@{ 'Textfeld 1' = 'Hallo' })

        $out = @(ConvertTo-TableRows -Columns @('Textfeld_1') -Rows $rows)

        $out[0].Textfeld_1 | Should -Be ''
    }

    It 'liefert bei keinen Zeilen ein leeres Array' {
        $out = @(ConvertTo-TableRows -Columns @('A', 'B') -Rows @())

        $out.Count | Should -Be 0
    }

    It 'liefert bei leeren Spalten leere Objekte ohne Eigenschaften' {
        $rows = @([pscustomobject]@{ A = '1' })

        $out = @(ConvertTo-TableRows -Columns @() -Rows $rows)

        $out.Count | Should -Be 1
        @($out[0].PSObject.Properties).Count | Should -Be 0
    }

    It 'nimmt beim Umbenennen (Rename) die Zellwerte mit' {

        $rows = @([pscustomobject]@{ 'Textfeld 1' = 'Hallo'; B = 'x' })

        $out = @(ConvertTo-TableRows -Columns @('Textfeld_1', 'B') -Rows $rows -Rename @{ 'Textfeld_1' = 'Textfeld 1' })

        $out[0].Textfeld_1 | Should -Be 'Hallo'
        $out[0].B | Should -Be 'x'
    }

    It 'verwirft bei doppelten Spaltennamen den späteren Eintrag' {
        $rows = @([pscustomobject]@{ A = '1' })

        $out = @(ConvertTo-TableRows -Columns @('A', 'A') -Rows $rows)

        $out[0].PSObject.Properties.Name | Should -Be @('A')
        $out[0].A | Should -Be '1'
    }
}
