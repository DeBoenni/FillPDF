# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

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

Describe 'Resolve-Mapping (_fileName reserved key and counter source)' {

    # Task 1 of docs/plans/output-file-name-template/plan.md: RED tests for the reserved
    # _fileName key (extracted into a [ref] out parameter, validated like a field entry)
    # and the new counter source key.

    BeforeAll {

        . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-DateString.ps1')
        . (Join-Path $PSScriptRoot '..' 'functions' 'Resolve-JsonInput.ps1')
        . (Join-Path $PSScriptRoot '..' 'functions' 'Resolve-Mapping.ps1')

        $script:fileNameTempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-resolve-mapping-fn-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:fileNameTempDir -Force | Out-Null
    }

    AfterAll {

        Remove-Item -LiteralPath $script:fileNameTempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'extracts the reserved _fileName key into the [ref] out parameter and keeps it out of the returned field map' {

        $fileNameSpec = $null
        $map = Resolve-Mapping -Mapping @{ '_fileName' = @{ value = 'Bericht' }; 'Textfeld 1' = 'LangerText' } -FileNameSpec ([ref]$fileNameSpec)

        $map.Keys | Should -Not -Contain '_fileName'
        $map.Keys | Should -Contain 'Textfeld 1'
        $fileNameSpec['value'] | Should -Be 'Bericht'
    }

    It 'normalizes a string shorthand _fileName entry to a column spec' {

        $fileNameSpec = $null
        $map = Resolve-Mapping -Mapping @{ '_fileName' = 'Nachname'; 'Textfeld 1' = 'LangerText' } -FileNameSpec ([ref]$fileNameSpec)

        $fileNameSpec['column'] | Should -Be 'Nachname'
        $map.Keys | Should -Not -Contain '_fileName'
    }

    It 'extracts _fileName from a raw JSON string mapping' {

        $fileNameSpec = $null
        $json = '{ "_fileName": { "concat": [ { "column": "Nachname" }, { "counter": { "pad": 3 } } ], "separator": "_" }, "Textfeld 1": "LangerText" }'
        $map = Resolve-Mapping -Mapping $json -FileNameSpec ([ref]$fileNameSpec)

        $map.Keys | Should -Not -Contain '_fileName'
        $fileNameSpec['concat'].Count | Should -Be 2
        $fileNameSpec['separator'] | Should -Be '_'
    }

    It 'extracts _fileName from a mapping file path' {

        $path = Join-Path $script:fileNameTempDir 'mapping-filename.json'
        Set-Content -LiteralPath $path -Value '{ "_fileName": "Nachname", "Textfeld 1": "LangerText" }' -Encoding utf8

        $fileNameSpec = $null
        $map = Resolve-Mapping -Mapping $path -FileNameSpec ([ref]$fileNameSpec)

        $map.Keys | Should -Not -Contain '_fileName'
        $fileNameSpec['column'] | Should -Be 'Nachname'
    }

    It 'leaves the out parameter null when the mapping has no _fileName key' {

        $fileNameSpec = $null
        $map = Resolve-Mapping -Mapping @{ 'Textfeld 1' = 'LangerText' } -FileNameSpec ([ref]$fileNameSpec)

        $fileNameSpec | Should -BeNullOrEmpty
        $map.Keys | Should -Contain 'Textfeld 1'
    }

    It 'validates the _fileName entry like a field entry: unknown key names _fileName' {

        $fileNameSpec = $null
        { Resolve-Mapping -Mapping @{ '_fileName' = @{ spalte = 'Nachname' } } -FileNameSpec ([ref]$fileNameSpec) } |
            Should -Throw -ExpectedMessage '*spalte*_fileName*'
    }

    It 'validates the _fileName entry like a field entry: two source keys throw naming _fileName' {

        $fileNameSpec = $null
        { Resolve-Mapping -Mapping @{ '_fileName' = @{ column = 'Nachname'; value = 'x' } } -FileNameSpec ([ref]$fileNameSpec) } |
            Should -Throw -ExpectedMessage '*exactly one source key*_fileName*'
    }

    It 'validates the _fileName entry like a field entry: dateFormat and map together throw naming _fileName' {

        $fileNameSpec = $null
        { Resolve-Mapping -Mapping @{ '_fileName' = @{ column = 'Nachname'; dateFormat = 'dd.MM.yyyy'; map = @{ 'x' = 'y' } } } -FileNameSpec ([ref]$fileNameSpec) } |
            Should -Throw -ExpectedMessage '*dateFormat*map*_fileName*'
    }

    It 'accepts counter as a source key with an integer value' {

        $map = Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ counter = 5 } }

        $map['Textfeld 1']['counter'] | Should -Be 5
    }

    It 'accepts counter as a source key with a start/pad object' {

        $map = Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ counter = @{ start = 5; pad = 3 } } }

        $map['Textfeld 1']['counter']['start'] | Should -Be 5
        $map['Textfeld 1']['counter']['pad'] | Should -Be 3
    }

    It 'accepts counter as a concat element source' {

        $map = Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ concat = @('Nachname', @{ counter = @{ pad = 3 } }); separator = '-' } }

        $map['Textfeld 1']['concat'][1]['counter']['pad'] | Should -Be 3
    }

    It 'throws a clean error when _fileName is present but no -FileNameSpec out parameter is given' {

        { Resolve-Mapping -Mapping @{ '_fileName' = 'Nachname'; 'Textfeld 1' = 'LangerText' } } |
            Should -Throw -ExpectedMessage '*_fileName*FileNameSpec*'
    }

    It 'throws when counter has a non-integer value, naming the field' {

        { Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ counter = 'eins' } } } |
            Should -Throw -ExpectedMessage '*counter*Textfeld 1*'
    }

    It 'throws when the counter object has a negative pad, naming the field' {

        { Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ counter = @{ start = 1; pad = -1 } } } } |
            Should -Throw -ExpectedMessage '*pad*Textfeld 1*'
    }

    It 'throws when the counter object has an unknown key, naming the field' {

        { Resolve-Mapping -Mapping @{ 'Textfeld 1' = @{ counter = @{ start = 1; step = 2 } } } } |
            Should -Throw -ExpectedMessage '*step*Textfeld 1*'
    }
}
