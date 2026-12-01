#Requires -Version 7.0

Describe 'ConvertTo-FieldMap' {

    BeforeAll {
        # ConvertTo-DateString seit Task 2 des extended-mapping-Plans: pro-Feld-dateFormat.
        . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-DateString.ps1')
        . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-FieldMap.ps1')
    }

    It 'maps PDF field names to the values of the mapped CSV columns' {
        $row = [pscustomobject]@{ LangerText = 'Ein langer Text'; ComicText = 'Pff!' }
        $fieldToColumn = [ordered]@{
            'Textfeld 1' = 'LangerText'
            'Textfeld 2' = 'ComicText'
        }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be 'Ein langer Text'
        $map['Textfeld 2'] | Should -Be 'Pff!'
    }

    It 'throws when a mapped column is missing from the data row' {
        $row = [pscustomobject]@{ LangerText = 'x' }
        $fieldToColumn = @{ 'Textfeld 1' = 'NichtVorhanden' }

        { ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn } |
            Should -Throw -ExpectedMessage '*mapped column*not found in data row*'
    }

    It 'converts a null CSV value to an empty string' {
        $row = [pscustomobject]@{ LangerText = $null }
        $fieldToColumn = @{ 'Textfeld 1' = 'LangerText' }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be ''
    }

    It 'ignores CSV columns without a mapping entry' {
        $row = [pscustomobject]@{ LangerText = 'x'; OhneMapping = 'y' }
        $fieldToColumn = @{ 'Textfeld 1' = 'LangerText' }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map.Keys | Should -Contain 'Textfeld 1'
        $map.Keys | Should -Not -Contain 'OhneMapping'
    }
}

Describe 'ConvertTo-FieldMap (extended mapping entries)' {

    It 'resolves a column spec object' {

        $row = [pscustomobject]@{ LangerText = 'Ein langer Text' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ column = 'LangerText' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be 'Ein langer Text'
    }

    It 'resolves a variable spec from -Variables' {

        $row = [pscustomobject]@{ LangerText = 'x' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ variable = 'SchoolName' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn -Variables @{ SchoolName = 'Grundschule am Testweg' }

        $map['Textfeld 1'] | Should -Be 'Grundschule am Testweg'
    }

    It 'resolves an env spec from the process environment' {

        [Environment]::SetEnvironmentVariable('FILLPDF_TEST_DISTRICT', 'Testbezirk')
        try {
            $row = [pscustomobject]@{ LangerText = 'x' }
            $fieldToColumn = @{ 'Textfeld 1' = @{ env = 'FILLPDF_TEST_DISTRICT' } }

            $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

            $map['Textfeld 1'] | Should -Be 'Testbezirk'
        }
        finally {
            [Environment]::SetEnvironmentVariable('FILLPDF_TEST_DISTRICT', $null)
        }
    }

    It 'resolves a literal value spec' {

        $row = [pscustomobject]@{ LangerText = 'x' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ value = 'Grundschule' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be 'Grundschule'
    }

    It 'joins concat parts with a single space as the default separator' {

        $row = [pscustomobject]@{ Vorname = 'Ada'; Nachname = 'Lovelace' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ concat = @('Vorname', 'Nachname') } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be 'Ada Lovelace'
    }

    It 'joins concat parts with an explicit separator' {

        $row = [pscustomobject]@{ Kl = '7a'; HJ = '2' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ concat = @('Kl', 'HJ'); separator = '|' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be '7a|2'
    }

    It 'joins concat parts with an empty separator' {

        $row = [pscustomobject]@{ Kl = '7a'; HJ = '2' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ concat = @('Kl', 'HJ'); separator = '' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be '7a2'
    }

    It 'accepts concat elements as string shorthand and as source objects' {

        [Environment]::SetEnvironmentVariable('FILLPDF_TEST_SUFFIX', 'X')
        try {
            $row = [pscustomobject]@{ Vorname = 'Ada' }
            $fieldToColumn = @{ 'Textfeld 1' = @{ concat = @('Vorname', @{ variable = 'Nachname' }, @{ env = 'FILLPDF_TEST_SUFFIX' }, @{ value = '!' }); separator = '-' } }

            $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn -Variables @{ Nachname = 'Lovelace' }

            $map['Textfeld 1'] | Should -Be 'Ada-Lovelace-X-!'
        }
        finally {
            [Environment]::SetEnvironmentVariable('FILLPDF_TEST_SUFFIX', $null)
        }
    }

    It 'applies map to the resolved value (strict hit)' {

        $row = [pscustomobject]@{ MarkierungHier = 'ja' }
        $fieldToColumn = @{ 'Markierfeld 1' = @{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Markierfeld 1'] | Should -Be '/Yes'
    }

    It 'throws when the resolved value has no map entry, naming only the reference' {

        $row = [pscustomobject]@{ MarkierungHier = 'geheimer-wert-123' }
        $fieldToColumn = @{ 'Markierfeld 1' = @{ column = 'MarkierungHier'; map = @{ ja = '/Yes' } } }

        $err = { ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn } |
            Should -Throw -ExpectedMessage '*Markierfeld 1*no map entry*MarkierungHier*' -PassThru
        ($err.Exception.Message) | Should -Not -BeLike '*geheimer-wert-123*'
    }

    It 'treats map keys case-sensitively' {

        $row = [pscustomobject]@{ MarkierungHier = 'ja' }
        $fieldToColumn = @{ 'Markierfeld 1' = @{ column = 'MarkierungHier'; map = @{ Ja = '/Yes' } } }

        { ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn } |
            Should -Throw -ExpectedMessage '*Markierfeld 1*no map entry*'
    }

    It 'resolves composite map keys via concat + separator + map' {

        $row = [pscustomobject]@{ Kl = '7a'; HJ = '2' }
        $fieldToColumn = @{ 'Halbjahr' = @{ concat = @('Kl', 'HJ'); separator = '|'; map = @{ '7a|1' = '1.'; '7a|2' = '2.' } } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Halbjahr'] | Should -Be '2.'
    }

    It 'formats a DateTime column value with the per-field dateFormat in invariant culture' {

        $row = [pscustomobject]@{ AusgDatum = [datetime]'2026-11-27' }
        $fieldToColumn = @{ 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Datum'] | Should -Be '27.11.2026'
    }

    It 'leaves a date-looking CSV string untouched even with a dateFormat' {

        $row = [pscustomobject]@{ AusgDatum = '27.11.2026' }
        $fieldToColumn = @{ 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Datum'] | Should -Be '27.11.2026'
    }

    It 'converts a null value of a spec entry to an empty string' {

        $row = [pscustomobject]@{ LangerText = $null }
        $fieldToColumn = @{ 'Textfeld 1' = @{ column = 'LangerText' } }

        $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

        $map['Textfeld 1'] | Should -Be ''
    }

    It 'throws a clean error naming only the missing column, never row values' {

        $row = [pscustomobject]@{ Geheim = 'super-geheimer-zellwert' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ column = 'NichtVorhanden' } }

        $err = { ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn } |
            Should -Throw -ExpectedMessage '*NichtVorhanden*Textfeld 1*' -PassThru
        ($err.Exception.Message) | Should -Not -BeLike '*super-geheimer-zellwert*'
    }

    It 'throws a clean error naming only the missing variable, never variable values' {

        $row = [pscustomobject]@{ LangerText = 'x' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ variable = 'SchoolName' } }

        $err = { ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn -Variables @{ Anderer = 'geheimer-variablenwert' } } |
            Should -Throw -ExpectedMessage '*SchoolName*Textfeld 1*' -PassThru
        ($err.Exception.Message) | Should -Not -BeLike '*geheimer-variablenwert*'
    }

    It 'throws a clean error naming only the missing environment variable' {

        $row = [pscustomobject]@{ LangerText = 'x' }
        $fieldToColumn = @{ 'Textfeld 1' = @{ env = 'FILLPDF_TEST_MISSING' } }

        { ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn } |
            Should -Throw -ExpectedMessage '*FILLPDF_TEST_MISSING*Textfeld 1*'
    }

    It 'formats dates with the invariant culture even when CurrentCulture is de-DE' {

        $previous = [cultureinfo]::CurrentCulture
        [cultureinfo]::CurrentCulture = [cultureinfo]::GetCultureInfo('de-DE')
        try {
            $row = [pscustomobject]@{ AusgDatum = [datetime]'2026-11-27' }
            $fieldToColumn = @{ 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'dd/MM/yyyy' } }

            $map = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumn

            # '/' is the culture-sensitive date separator in de-DE; invariant culture keeps it literal.
            $map['Datum'] | Should -Be '27/11/2026'
        }
        finally {
            [cultureinfo]::CurrentCulture = $previous
        }
    }
}
