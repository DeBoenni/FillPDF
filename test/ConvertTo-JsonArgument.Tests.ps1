#Requires -Version 7.0

Describe 'ConvertTo-JsonArgument' {

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-JsonArgument.ps1')
        $script:createdFiles = @()
    }

    AfterEach {
        foreach ($file in $script:createdFiles) {
            Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        }
        $script:createdFiles = @()
        [Environment]::SetEnvironmentVariable('FILLPDF_JSON_DATA', $null)
        [Environment]::SetEnvironmentVariable('FILLPDF_JSON_MAPPING', $null)
    }


    It 'returns the JSON inline when it fits the limit, without env var or temp file' {

        $result = ConvertTo-JsonArgument -Name 'Data' -Value @{ a = 1 } -MaxInlineLength 30000

        $result.Text | Should -Be '{"a":1}'
        $result.SpillFile | Should -BeNullOrEmpty
        $result.EnvVar | Should -BeNullOrEmpty
        [Environment]::GetEnvironmentVariable('FILLPDF_JSON_DATA') | Should -BeNullOrEmpty
    }

    It 'round-trips a DateTime value through the JSON form (relevant for per-field dateFormat across the child process)' {

        $result = ConvertTo-JsonArgument -Name 'Data' -Value @([pscustomobject]@{ AusgDatum = [datetime]'2026-11-27' })

        # @(): ein einzelnes Array-Element entrollt sonst bei der Zuweisung zur Skalar.
        $parsed = @(ConvertFrom-Json -InputObject $result.Text -AsHashtable)
        $parsed[0]['AusgDatum'] | Should -BeOfType [datetime]
        $parsed[0]['AusgDatum'] | Should -Be ([datetime]'2026-11-27')
    }

    It 'spills to a temp file plus env var when the payload exceeds the limit' {

        $result = ConvertTo-JsonArgument -Name 'Mapping' -Value @{ big = ('x' * 100) } -MaxInlineLength 10

        $result.Text | Should -BeNullOrEmpty
        $result.SpillFile | Should -Exist
        $result.EnvVar | Should -Be 'FILLPDF_JSON_MAPPING'
        [Environment]::GetEnvironmentVariable('FILLPDF_JSON_MAPPING') | Should -Be $result.SpillFile

        $reparsed = Get-Content -LiteralPath $result.SpillFile -Raw | ConvertFrom-Json -AsHashtable
        $reparsed['big'] | Should -Be ('x' * 100)

        $script:createdFiles += $result.SpillFile
    }
}
