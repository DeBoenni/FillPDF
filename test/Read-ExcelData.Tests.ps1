#Requires -Version 7.0

BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'functions' 'Read-ExcelData.ps1')

    $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) `
    ("Read-ExcelData.Tests_" + [System.IO.Path]::GetRandomFileName())

    New-Item -ItemType Directory -Path $script:TempDir -Force | Out-Null
}

AfterAll {
    Remove-Item -LiteralPath $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Read-ExcelData' {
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

        # Erstellt ein Arbeitsblatt ohne Datenzeilen.
        # Das Cmdlet stammt wie Import-Excel aus dem ImportExcel-Modul.
        New-ExcelPackage -Path $excel |
        Close-ExcelPackage

        {
            Read-ExcelData -Path $excel
        } | Should -Throw -ExpectedMessage '*no data rows*'
    }
}