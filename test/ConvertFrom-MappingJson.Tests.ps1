#Requires -Version 7.0

Describe 'ConvertFrom-MappingJson' {

    BeforeAll {
        # GUI-Helfer (ADR 0009): Mapping-JSON der Rohansicht in Grid-Einträge zerlegen. Läuft ohne WPF.
        . (Join-Path $PSScriptRoot '..' 'gui' 'functions' 'ConvertFrom-MappingJson.ps1')
    }

    It 'zerlegt einfache Feld → Spalten-Einträge (String-Werte) in Simple' {
        $result = ConvertFrom-MappingJson -JsonText '{"Textfeld 1":"Textfeld 1","Markierfeld 1":"Markierfeld 1"}'

        $result.Simple.Count | Should -Be 2
        $result.Simple[0].Field | Should -Be 'Textfeld 1'
        $result.Simple[0].Column | Should -Be 'Textfeld 1'
        $result.Extended.Count | Should -Be 0
    }

    It 'behält erweiterte Specs (Objekt-Werte) unverändert in Extended' {
        $json = '{"Schulname":{"variable":"SchoolName"},"Datum":{"column":"AusgDatum","dateFormat":"dd.MM.yyyy"}}'

        $result = ConvertFrom-MappingJson -JsonText $json

        $result.Simple.Count | Should -Be 0
        $result.Extended.Count | Should -Be 2
        $result.Extended['Schulname'].variable | Should -Be 'SchoolName'
        $result.Extended['Datum'].dateFormat | Should -Be 'dd.MM.yyyy'
    }

    It 'mischt einfache und erweiterte Einträge' {
        $json = '{"A":"A","B":{"value":"x"}}'

        $result = ConvertFrom-MappingJson -JsonText $json

        $result.Simple.Count | Should -Be 1
        $result.Simple[0].Field | Should -Be 'A'
        $result.Extended.Count | Should -Be 1
        $result.Extended['B'].value | Should -Be 'x'
    }

    It 'liefert bei leerem Objekt leere Simple- und Extended-Mengen' {
        $result = ConvertFrom-MappingJson -JsonText '{}'

        $result.Simple.Count | Should -Be 0
        $result.Extended.Count | Should -Be 0
    }

    It 'wirft bei ungültigem JSON' {
        { ConvertFrom-MappingJson -JsonText '{kein json' } | Should -Throw -ExpectedMessage '*gültiges JSON*'
    }

    It 'wirft bei leerem Text' {
        { ConvertFrom-MappingJson -JsonText '' } | Should -Throw
        { ConvertFrom-MappingJson -JsonText '   ' } | Should -Throw
    }

    It 'wirft, wenn die Wurzel kein Objekt ist' {
        { ConvertFrom-MappingJson -JsonText '["A"]' } | Should -Throw -ExpectedMessage '*Objekt*'
        { ConvertFrom-MappingJson -JsonText '"nur text"' } | Should -Throw -ExpectedMessage '*Objekt*'
    }

    It 'wirft bei leerem Feldnamen' {
        { ConvertFrom-MappingJson -JsonText '{"":"A"}' } | Should -Throw -ExpectedMessage '*Feldname*'
    }

    It 'wirft bei Werten, die weder Zeichenkette noch Objekt sind' {
        { ConvertFrom-MappingJson -JsonText '{"A":42}' } | Should -Throw -ExpectedMessage '*Zeichenkette*'
        { ConvertFrom-MappingJson -JsonText '{"A":true}' } | Should -Throw -ExpectedMessage '*Zeichenkette*'
    }
}
