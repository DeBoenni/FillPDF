#Requires -Version 7.0

Describe 'ConvertFrom-ClipboardTable' {

    BeforeAll {
        # GUI-Helfer (PoC, ADR 0008): TSV-Zwischenablage -> Spalten + Zeilen. Läuft ohne WPF.
        . (Join-Path $PSScriptRoot '..' 'gui' 'functions' 'ConvertFrom-ClipboardTable.ps1')
    }

    It 'parst Kopfzeile und Datenzeilen aus TSV (LF)' {
        $table = ConvertFrom-ClipboardTable -Text "Name`tAlter`nAnna`t30`nBen`t25"

        $table.Columns | Should -Be @('Name', 'Alter')
        $table.Rows.Count | Should -Be 2
        $table.Rows[0].Name | Should -Be 'Anna'
        $table.Rows[0].Alter | Should -Be '30'
        $table.Rows[1].Name | Should -Be 'Ben'
    }

    It 'akzeptiert CRLF-Zeilenenden und ignoriert die leere Schlusszeile' {
        $table = ConvertFrom-ClipboardTable -Text "A`tB`r`n1`t2`r`n"

        $table.Columns | Should -Be @('A', 'B')
        $table.Rows.Count | Should -Be 1
        $table.Rows[0].B | Should -Be '2'
    }

    It 'ignoriert mehrere leere Schlusszeilen' {
        $table = ConvertFrom-ClipboardTable -Text "A`n1`n`n`n"

        $table.Rows.Count | Should -Be 1
        $table.Rows[0].A | Should -Be '1'
    }

    It 'ersetzt leere und doppelte Spaltennamen' {
        $table = ConvertFrom-ClipboardTable -Text "A`t`tA`n1`t2`t3"

        $table.Columns | Should -Be @('A', 'Spalte_2', 'A_2')
        $table.Rows[0].'Spalte_2' | Should -Be '2'
        $table.Rows[0].A_2 | Should -Be '3'
    }

    It 'füllt fehlende Zellen mit leeren Zeichenketten' {
        $table = ConvertFrom-ClipboardTable -Text "A`tB`tC`n1`t2"

        $table.Rows.Count | Should -Be 1
        $table.Rows[0].C | Should -Be ''
    }

    It 'behält leere Zellen am Zeilenende' {
        $table = ConvertFrom-ClipboardTable -Text "A`tB`n1`t"

        $table.Rows[0].B | Should -Be ''
    }

    It 'behält Zellen mit Semikolon und Anführungszeichen unverändert' {
        $table = ConvertFrom-ClipboardTable -Text "A`tB`n\"x;y\"`t\"z\""

        $table.Rows[0].A | Should -Be '"x;y"'
        $table.Rows[0].B | Should -Be '"z"'
    }

    It 'liefert leere Spalten und Zeilen bei leerem Text' {
        $table = ConvertFrom-ClipboardTable -Text ''

        $table.Columns.Count | Should -Be 0
        $table.Rows.Count | Should -Be 0
    }

    It 'liefert nur Spalten, wenn nur die Kopfzeile vorliegt' {
        $table = ConvertFrom-ClipboardTable -Text "A`tB"

        $table.Columns | Should -Be @('A', 'B')
        $table.Rows.Count | Should -Be 0
    }
}
