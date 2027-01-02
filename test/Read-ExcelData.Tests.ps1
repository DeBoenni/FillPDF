# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

﻿#Requires -Version 7.0

Describe 'Read-ExcelData' {

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'Read-ExcelData.ps1')

        $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) `
        ("Read-ExcelData.Tests_" + [System.IO.Path]::GetRandomFileName())

        New-Item -ItemType Directory -Path $script:TempDir -Force | Out-Null
    }

    AfterAll {
        Remove-Item -LiteralPath $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'returns one object per data row from an Excel workbook' {
        $excel = Join-Path $script:TempDir 'daten.xlsx'

        @(
            [PSCustomObject]@{
                Spalte1 = 'Alpha'
                Spalte2 = 1
            }
            [PSCustomObject]@{
                Spalte1 = 'Beta'
                Spalte2 = 2
            }
        ) | Export-Excel -Path $excel

        $rows = @(Read-ExcelData -Path $excel)

        $rows.Count | Should -Be 2
        $rows[0].Spalte1 | Should -Be 'Alpha'
        $rows[0].Spalte2 | Should -Be 1
        $rows[1].Spalte1 | Should -Be 'Beta'
        $rows[1].Spalte2 | Should -Be 2
    }

    It 'throws when the file does not exist' {
        {
            Read-ExcelData -Path (Join-Path $script:TempDir 'fehlt.xlsx')
        } | Should -Throw -ExpectedMessage '*file not found*'
    }

    It 'throws when the workbook contains no data rows' {
        $excel = Join-Path $script:TempDir 'leer.xlsx'

        # Arbeitsblatt mit Kopfzeile, aber ohne Datenzeilen.
        # Export-Excel stammt wie Import-Excel aus dem ImportExcel-Modul.
        'Spalte1' | Export-Excel -Path $excel -WorksheetName 'Daten' -WarningAction SilentlyContinue

        {
            Read-ExcelData -Path $excel -WarningAction SilentlyContinue
        } | Should -Throw -ExpectedMessage '*no data rows*'
    }

    It 'reads a workbook whose file name contains wildcard characters literally, not a wildcard-matched sibling' {

        $normal  = Join-Path $script:TempDir 'wildcard-normal.xlsx'
        $bracket = Join-Path $script:TempDir 'mappe[1].xlsx'
        # 'mappe[1].xlsx' interpreted as a wildcard matches this decoy file.
        $decoy   = Join-Path $script:TempDir 'mappe1.xlsx'

        @([PSCustomObject]@{ Spalte1 = 'Richtig' }) | Export-Excel -Path $normal
        # Literal copy, so the bracketed name is preserved on disk.
        [System.IO.File]::Copy($normal, $bracket)
        @([PSCustomObject]@{ Spalte1 = 'Falsch'  }) | Export-Excel -Path $decoy

        $rows = @(Read-ExcelData -Path $bracket)

        $rows.Count | Should -Be 1
        $rows[0].Spalte1 | Should -Be 'Richtig'
    }

    It 'reads a bracketed workbook even when no wildcard-matched file exists' {

        $source  = Join-Path $script:TempDir 'wildcard-quelle.xlsx'
        $bracket = Join-Path $script:TempDir 'mappe[2].xlsx'

        @([PSCustomObject]@{ Spalte1 = 'Allein' }) | Export-Excel -Path $source
        [System.IO.File]::Copy($source, $bracket)

        $rows = @(Read-ExcelData -Path $bracket)

        $rows.Count | Should -Be 1
        $rows[0].Spalte1 | Should -Be 'Allein'
    }

    It 'reads the first worksheet and ignores later ones' {
        $excel = Join-Path $script:TempDir 'zwei-arbeitsblaetter.xlsx'

        @([PSCustomObject]@{ Spalte1 = 'Erstes' }) |
            Export-Excel -Path $excel -WorksheetName 'Erstes'
        @([PSCustomObject]@{ Spalte1 = 'Zweites' }) |
            Export-Excel -Path $excel -WorksheetName 'Zweites'

        $rows = @(Read-ExcelData -Path $excel)

        $rows.Count | Should -Be 1
        $rows[0].Spalte1 | Should -Be 'Erstes'
    }
}