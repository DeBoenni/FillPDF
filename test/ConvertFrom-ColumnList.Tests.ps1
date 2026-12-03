#Requires -Version 7.0

Describe 'ConvertFrom-ColumnList' {

    BeforeAll {
        # GUI-Helfer (ADR 0009): Spaltennamen zeilenweise -> eindeutige Spaltenliste. Läuft ohne WPF.
        . (Join-Path $PSScriptRoot '..' 'gui' 'functions' 'ConvertFrom-ColumnList.ps1')
    }

    It 'liest einen Spaltennamen pro Zeile (LF)' {
        $cols = ConvertFrom-ColumnList -Text "Name`nAlter`nOrt"

        $cols | Should -Be @('Name', 'Alter', 'Ort')
    }

    It 'akzeptiert CRLF und ignoriert leere Schlusszeilen' {
        $cols = ConvertFrom-ColumnList -Text "A`tB`r`nC`r`n`r`n"

        $cols | Should -Be @("A`tB", 'C')
    }

    It 'ignoriert leere Zeilen und trimmt Leerzeichen um die Namen' {
        $cols = ConvertFrom-ColumnList -Text "  Name  `n`nAlter`n"

        $cols | Should -Be @('Name', 'Alter')
    }

    It 'behält Spaltennamen mit Leerzeichen und Semikolon (PDF-Feldnamen)' {
        $cols = ConvertFrom-ColumnList -Text "Textfeld 1`nA;B"

        $cols | Should -Be @('Textfeld 1', 'A;B')
    }

    It 'nummeriert doppelte Namen mit _2, _3 … durch' {
        $cols = ConvertFrom-ColumnList -Text "A`nB`nA`nA"

        $cols | Should -Be @('A', 'B', 'A_2', 'A_3')
    }

    It 'nummeriert Namen durch, die es schon als vorhandene Spalte gibt' {
        $cols = ConvertFrom-ColumnList -Text "A`nC" -ExistingColumns @('A', 'B')

        $cols | Should -Be @('A_2', 'C')
    }

    It 'liefert ein leeres Array bei leerem Text' {
        $cols = ConvertFrom-ColumnList -Text ''

        $cols.Count | Should -Be 0
    }

    It 'liefert ein leeres Array, wenn nur Leerzeilen übergeben werden' {
        $cols = ConvertFrom-ColumnList -Text "`n  `n`r`n"

        $cols.Count | Should -Be 0
    }
}
