#Requires -Version 7.0

BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-FieldMap.ps1')
}

Describe 'ConvertTo-FieldMap' {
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
