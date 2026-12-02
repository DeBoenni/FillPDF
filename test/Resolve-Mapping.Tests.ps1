#Requires -Version 7.0

Describe 'Resolve-Mapping' {

    # Task 1 of docs/plans/extended-mapping/plan.md wrote this file without dot-sourcing the
    # then-missing function (RED state: every It failed with "command not found"). Task 2 added
    # the dot-sources below (Resolve-Mapping needs Resolve-JsonInput and ConvertTo-DateString).

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-DateString.ps1')
        . (Join-Path $PSScriptRoot '..' 'functions' 'Resolve-JsonInput.ps1')
        . (Join-Path $PSScriptRoot '..' 'functions' 'Resolve-Mapping.ps1')

        $script:tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-resolve-mapping-test-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
    }

    AfterAll {
        Remove-Item -LiteralPath $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }


    It 'accepts a path to a JSON mapping file and preserves the field keys' {

        $path = Join-Path $script:tempDir 'mapping.json'
        Set-Content -LiteralPath $path -Value '{ "Textfeld 1": "LangerText", "Note Deutsch": "D" }' -Encoding utf8

        $map = Resolve-Mapping -Mapping $path

        (@($map.Keys) -join ',') | Should -Be 'Textfeld 1,Note Deutsch'
        $map['Textfeld 1']['column'] | Should -Be 'LangerText'
        $map['Note Deutsch']['column'] | Should -Be 'D'
    }

    It 'accepts a raw JSON string' {

        $json = '{ "Textfeld 1": "LangerText", "Datum": { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" } }'

        $map = Resolve-Mapping -Mapping $json

        (@($map.Keys) -join ',') | Should -Be 'Textfeld 1,Datum'
        $map['Textfeld 1']['column'] | Should -Be 'LangerText'
        $map['Datum']['column'] | Should -Be 'AusgDatum'
        $map['Datum']['dateFormat'] | Should -Be 'dd.MM.yyyy'
    }

    It 'accepts a hashtable' {

        $mapping = [ordered]@{
            'Textfeld 1' = 'LangerText'
            'Datum'      = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' }
        }

        $map = Resolve-Mapping -Mapping $mapping

        $map['Textfeld 1']['column'] | Should -Be 'LangerText'
        $map['Datum']['dateFormat'] | Should -Be 'dd.MM.yyyy'
    }

    It 'accepts a PSCustomObject' {

        $mapping = [pscustomobject]@{ 'Textfeld 1' = 'LangerText'; 'Schulform' = @{ value = 'Grundschule' } }

        $map = Resolve-Mapping -Mapping $mapping

        $map['Textfeld 1']['column'] | Should -Be 'LangerText'
        $map['Schulform']['value'] | Should -Be 'Grundschule'
    }

    It 'normalizes a string shorthand entry to a column spec' {

        $map = Resolve-Mapping -Mapping @{ 'Note Deutsch' = 'D' }

        $map['Note Deutsch']['column'] | Should -Be 'D'
    }

    It 'keeps the source keys column, variable, env, value and concat' {

        $mapping = [ordered]@{
            'AusDatum'   = @{ column = 'AusgDatum' }
            'Schulname'  = @{ variable = 'SchoolName' }
            'Schulbezirk' = @{ env = 'DISTRICT' }
            'Schulform'  = @{ value = 'Grundschule' }
            'Name'       = @{ concat = @('Vorname', 'Nachname'); separator = ' ' }
        }

        $map = Resolve-Mapping -Mapping $mapping

        $map['AusDatum']['column'] | Should -Be 'AusgDatum'
        $map['Schulname']['variable'] | Should -Be 'SchoolName'
        $map['Schulbezirk']['env'] | Should -Be 'DISTRICT'
        $map['Schulform']['value'] | Should -Be 'Grundschule'
        ($map['Name']['concat'] -join '|') | Should -Be 'Vorname|Nachname'
        $map['Name']['separator'] | Should -Be ' '
    }

    It 'keeps concat elements that are objects with a single source key' {

        $mapping = @{ 'Name' = @{ concat = @(@{ variable = 'Nachname' }, 'Vorname', @{ env = 'DISTRICT' }, @{ value = '!' }) } }

        $map = Resolve-Mapping -Mapping $mapping

        $map['Name']['concat'].Count | Should -Be 4
        $map['Name']['concat'][0]['variable'] | Should -Be 'Nachname'
        $map['Name']['concat'][1] | Should -Be 'Vorname'
        $map['Name']['concat'][2]['env'] | Should -Be 'DISTRICT'
        $map['Name']['concat'][3]['value'] | Should -Be '!'
    }

    It 'normalizes the map modifier to a case-sensitive hashtable' {

        $map = Resolve-Mapping -Mapping @{ 'Markierfeld 1' = @{ column = 'MarkierungHier'; map = @{ 'Ja' = '/Yes' } } }

        $map['Markierfeld 1']['map'].Contains('Ja') | Should -BeTrue
        $map['Markierfeld 1']['map'].Contains('ja') | Should -BeFalse
    }

    It 'throws when a string input is neither an existing file nor valid JSON' {

        { Resolve-Mapping -Mapping 'no-such-file-and-no-json' } |
            Should -Throw -ExpectedMessage '*neither an existing file nor valid JSON*'
    }

    It 'throws when the mapping has no entries' {

        { Resolve-Mapping -Mapping @{} } | Should -Throw -ExpectedMessage '*no entries*'
    }

    It 'throws on an unknown key in an entry, naming the key and the field' {

        { Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ column = 'LangerText'; spalte = 'x' } } } |
            Should -Throw -ExpectedMessage '*spalte*Textfeld 1*'
    }

    It 'throws when an entry has no source key' {

        { Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ dateFormat = 'dd.MM.yyyy' } } } |
            Should -Throw -ExpectedMessage '*exactly one source key*Textfeld 1*'
    }

    It 'throws when an entry has two source keys' {

        { Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ column = 'LangerText'; value = 'x' } } } |
            Should -Throw -ExpectedMessage '*exactly one source key*Textfeld 1*'
    }

    It 'throws when concat is empty' {

        { Resolve-Mapping -Mapping @{ 'Name' = @{ concat = @() } } } |
            Should -Throw -ExpectedMessage '*concat*empty*Name*'
    }

    It 'throws when a concat element has two source keys' {

        { Resolve-Mapping -Mapping @{ 'Name' = @{ concat = @(@{ column = 'A'; value = 'B' }) } } } |
            Should -Throw -ExpectedMessage '*exactly one source key*Name*'
    }

    It 'throws when dateFormat and map are combined on one entry' {

        { Resolve-Mapping -Mapping @{ 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy'; map = @{ 'x' = 'y' } } } } |
            Should -Throw -ExpectedMessage '*dateFormat*map*Datum*'
    }

    It 'throws on an invalid dateFormat before any PDF is written, naming the field and the format' {

        { Resolve-Mapping -Mapping @{ 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'Q' } } } |
            Should -Throw -ExpectedMessage '*Datum*Q*'
    }
}
