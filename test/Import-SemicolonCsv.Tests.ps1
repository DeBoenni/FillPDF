# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

Describe 'Import-SemicolonCsv' {

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'Import-SemicolonCsv.ps1')

        $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) `
        ("Import-SemicolonCsv.Tests_" + [System.IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $script:TempDir -Force | Out-Null
    }

    AfterAll {
        Remove-Item -LiteralPath $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'returns one object per data row with semicolon-separated columns' {
        $csv = Join-Path $script:TempDir 'daten.csv'
        Set-Content -LiteralPath $csv -Value "Spalte1;Spalte2`nAlpha;1`nBeta;2" -Encoding utf8

        $rows = @(Import-SemicolonCsv -Path $csv)

        $rows.Count | Should -Be 2
        $rows[0].Spalte1 | Should -Be 'Alpha'
        $rows[0].Spalte2 | Should -Be '1'
        $rows[1].Spalte1 | Should -Be 'Beta'
        $rows[1].Spalte2 | Should -Be '2'
    }

    It 'skips blank lines' {
        $csv = Join-Path $script:TempDir 'leerzeilen.csv'
        Set-Content -LiteralPath $csv -Value "Spalte1;Spalte2`n`nAlpha;1`n   `nBeta;2" -Encoding utf8

        $rows = @(Import-SemicolonCsv -Path $csv)

        $rows.Count | Should -Be 2
        $rows[1].Spalte1 | Should -Be 'Beta'
    }

    It 'decodes windows-1252 content after registering the code pages provider' {
        $csv = Join-Path $script:TempDir 'cp1252.csv'
        # 'Name;Zahl' + LF + 'Käse;1' als rohe Windows-1252-Bytes (ä = 0xE4)
        [System.IO.File]::WriteAllBytes($csv, [byte[]](
                0x4E, 0x61, 0x6D, 0x65, 0x3B, 0x5A, 0x61, 0x68, 0x6C, 0x0A,
                0x4B, 0xE4, 0x73, 0x65, 0x3B, 0x31))

        $rows = @(Import-SemicolonCsv -Path $csv -EncodingName 'windows-1252')

        $rows[0].Name | Should -Be 'Käse'
        $rows[0].Zahl | Should -Be '1'
    }

    It 'throws when the file does not exist' {
        { Import-SemicolonCsv -Path (Join-Path $script:TempDir 'fehlt.csv') } |
            Should -Throw -ExpectedMessage '*file not found*'
    }

    It 'throws when the file contains only a header line' {
        $csv = Join-Path $script:TempDir 'nur_kopfzeile.csv'
        Set-Content -LiteralPath $csv -Value 'Spalte1;Spalte2' -Encoding utf8

        { Import-SemicolonCsv -Path $csv } |
            Should -Throw -ExpectedMessage '*no data rows*'
    }

    It 'preserves multiline quoted fields containing semicolons and blank lines' {
        $csv = Join-Path $script:TempDir 'mehrzeiliges_feld.csv'
        $csvContent = "Name;Bemerkung`nMueller;`"Erste Zeile; mit Semikolon`n`nDritte Zeile`"`nSchmidt;Einzeilig"
        [System.IO.File]::WriteAllText(
            $csv,
            $csvContent,
            [System.Text.UTF8Encoding]::new($false)
        )

        $rows = @(Import-SemicolonCsv -Path $csv)

        $rows.Count | Should -Be 2
        $rows[0].Name | Should -Be 'Mueller'
        $rows[0].Bemerkung |
        Should -Be "Erste Zeile; mit Semikolon`n`nDritte Zeile"
        $rows[1].Name | Should -Be 'Schmidt'
        $rows[1].Bemerkung | Should -Be 'Einzeilig'
    }
}
