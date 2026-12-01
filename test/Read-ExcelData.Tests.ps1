#Requires -Version 7.0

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