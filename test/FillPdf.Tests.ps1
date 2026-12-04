#Requires -Version 7.6

BeforeAll {

    $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
    $script:fillPdfPath = Join-Path $script:repoRoot 'FillPdf.ps1'
    $script:template = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
    $script:dataPath = Join-Path $PSScriptRoot 'test-data' 'data.csv'
    $script:mappingPath = Join-Path $PSScriptRoot 'test-mapping' 'mapping.json'

    $script:templateNoten = Join-Path $PSScriptRoot 'pdf-templates' 'test_Notenzeugnis.pdf'
    $script:dataNoten = Join-Path $PSScriptRoot 'test-data' 'test_Notenzeugnis.xlsx'

    # iText laden, damit die Feldwerte der Ausgabedateien zurückgelesen werden können.
    . (Join-Path $script:repoRoot 'functions' 'Import-iText.ps1')
    [void](Import-iText)
    . (Join-Path $script:repoRoot 'functions' 'Get-PdfFieldNames.ps1')

    # Ruft FillPdf.ps1 im selben Prozess auf und liefert Exitcode und konsolidierte Ausgabe
    # zurück. Erfolg ohne explizites exit setzen $LASTEXITCODE nicht, deshalb wird der
    # Exitcode über $? bestimmt.
    function Invoke-FillPdf {

        param(
            [string]$Template,
            [object]$Data,
            [object]$Mapping,
            [object]$Variables,
            [string]$OutputDir,
            [switch]$NoFlatten
        )
        $arguments = @{
            Template  = $Template
            Data      = $Data
            Mapping   = $Mapping
            OutputDir = $OutputDir
        }
        if ($null -ne $Variables) { $arguments.Variables = $Variables }
        if ($NoFlatten) { $arguments.NoFlatten = $true }
        $text = @(& $script:fillPdfPath @arguments 6>&1 2>&1 | ForEach-Object { [string]$_ })
        $exitCode = if ($?) { 0 } else { $LASTEXITCODE }
        return [pscustomobject]@{ ExitCode = $exitCode; Text = $text }
    }

    # Liest den Wert eines AcroForm-Feldes aus einer PDF (wie im Smoke-Harness).
    function Get-PdfFieldValue {

        param([string]$Path, [string]$Field)
        $document = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($Path))
        try {
            $form = [iText.Forms.PdfAcroForm]::GetAcroForm($document, $false)
            if ($null -eq $form) { return $null }
            $formField = $form.GetField($Field)
            if ($null -eq $formField) { return $null }
            return $formField.GetValueAsString()
        }
        finally {
            $document.Close()
        }
    }
}

Describe 'FillPdf.ps1 entry point (in-process)' {

    BeforeEach {

        $script:outDir = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-test-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:outDir -Force | Out-Null
    }

    AfterEach {

        Remove-Item -LiteralPath $script:outDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'fills the template in a single in-process run' {

        $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
            -Mapping $script:mappingPath -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        (Join-Path $script:outDir 'test_filled_1.pdf') | Should -Exist
    }

    It 'reports exit code 1 and a stderr message on failure' {

        $result = Invoke-FillPdf -Template (Join-Path $script:outDir 'missing.pdf') `
            -Data $script:dataPath -Mapping $script:mappingPath -OutputDir $script:outDir

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike '*not found*'
    }

    It 'creates a missing -OutputDir literally, even when the name contains wildcard characters' {

        # CWE-73/Regression: -OutputDir ist ein CLI-Argument (Trust Boundary) und darf keine
        # Wildcard-Auswertung erfahren. "w<guid>[d]" matcht als Wildcard das vorhandene
        # "w<guid>d" - das Verzeichnis muss aber wörtlich als "w<guid>[d]" angelegt werden.
        $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('fillpdf-wild-' + [guid]::NewGuid().ToString('N'))
        $suffix = [guid]::NewGuid().ToString('N')
        try {
            New-Item -ItemType Directory -Path (Join-Path $tempRoot ('w' + $suffix + 'd')) -Force | Out-Null
            $wildOut = Join-Path $tempRoot ('w' + $suffix + '[d]')

            $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
                -Mapping $script:mappingPath -OutputDir $wildOut -NoFlatten

            $result.ExitCode | Should -Be 0
            # Should -Exist wertet Wildcards aus - hier bewusst -LiteralPath verwenden
            (Test-Path -LiteralPath $wildOut -PathType Container) | Should -Be $true
            (Test-Path -LiteralPath (Join-Path $wildOut 'test_filled_1.pdf') -PathType Leaf) | Should -Be $true
            # das wildcard-gematchte Verzeichnis darf nicht als Ausgabewurzel verwendet werden
            (Test-Path -LiteralPath (Join-Path $tempRoot ('w' + $suffix + 'd') 'test_filled_1.pdf')) |
                Should -Be $false
        }
        finally {
            Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'FillPdf.ps1 extended inputs (end-to-end)' {

    BeforeEach {

        $script:outDir = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-test-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:outDir -Force | Out-Null
    }

    AfterEach {

        Remove-Item -LiteralPath $script:outDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'accepts -Mapping as a raw JSON string' {

        $mappingJson = '{ "Textfeld 1": "LangerText", "Markierfeld 1": "MarkierungHier", "Markierfeld 2": "MarkierungDa", "Textfeld 2": "ComicText", "Kombinationsfeld 1": "Auswahl" }'
        $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
            -Mapping $mappingJson -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'ä ü ö é à hallööchen'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
    }

    It 'accepts -Data as a raw JSON string of rows and translates values via map to /Btn states' {

        $dataJson = '[{"LangerText":"Json Text","MarkierungHier":"ja","MarkierungDa":"nein","ComicText":"Pumuckl","Auswahl":"Eintrag1"}]'
        $mappingJson = '{ "Textfeld 1": "LangerText", "Textfeld 2": "ComicText", "Kombinationsfeld 1": "Auswahl", "Markierfeld 1": { "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }, "Markierfeld 2": { "column": "MarkierungDa", "map": { "ja": "/Yes", "nein": "/Off" } } }'
        $result = Invoke-FillPdf -Template $script:template -Data $dataJson `
            -Mapping $mappingJson -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'Json Text'
        Get-PdfFieldValue -Path $pdf -Field 'Kombinationsfeld 1' | Should -Be 'Eintrag1'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 2' | Should -Be 'Off'
    }

    It 'accepts object -Mapping, -Data and -Variables directly' {

        $rows = @([pscustomobject]@{ LangerText = 'Ada'; ComicText = 'Lovelace'; MarkierungHier = 'ja'; MarkierungDa = '/Off'; Auswahl = 'Eintrag2' })
        $mappingObj = [ordered]@{
            'Textfeld 1'         = @{ concat = @('LangerText', 'ComicText') }
            'Textfeld 2'         = @{ variable = 'Comic' }
            'Markierfeld 1'      = @{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } }
            'Markierfeld 2'      = 'MarkierungDa'
            'Kombinationsfeld 1' = @{ value = 'Eintrag1' }
        }

        $result = Invoke-FillPdf -Template $script:template -Data $rows -Mapping $mappingObj `
            -Variables @{ Comic = 'Grace' } -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'Ada Lovelace'
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 2' | Should -Be 'Grace'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 2' | Should -Be 'Off'
        Get-PdfFieldValue -Path $pdf -Field 'Kombinationsfeld 1' | Should -Be 'Eintrag1'
    }

    It 'Notenzeugnis end-to-end: per-field dateFormat, env source and map' {

        [Environment]::SetEnvironmentVariable('FILLPDF_TEST_DISTRICT', 'Testbezirk 42')
        try {
            $mappingJson = '{ "Datum": { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }, "Klasse": "Kl", "Informationen zur Schule": { "env": "FILLPDF_TEST_DISTRICT" }, "Beiblatt": { "column": "Beibl620", "map": { "ja": "/ja", "nein": "/nein" } } }'
            $result = Invoke-FillPdf -Template $script:templateNoten -Data $script:dataNoten `
                -Mapping $mappingJson -OutputDir $script:outDir -NoFlatten
        }
        finally {
            [Environment]::SetEnvironmentVariable('FILLPDF_TEST_DISTRICT', $null)
        }

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_Notenzeugnis_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Datum' | Should -Be '27.11.2026'
        Get-PdfFieldValue -Path $pdf -Field 'Klasse' | Should -Be '3a'
        Get-PdfFieldValue -Path $pdf -Field 'Informationen zur Schule' | Should -Be 'Testbezirk 42'
        Get-PdfFieldValue -Path $pdf -Field 'Beiblatt' | Should -Be 'nein'
    }

    It 'exits 1 with a clean error when a mapping entry has an unknown source key, writing no PDF' {

        $mappingJson = '{ "Textfeld 1": { "spalte": "LangerText" } }'
        $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
            -Mapping $mappingJson -OutputDir $script:outDir

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike '*unknown key*spalte*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'exits 1 naming the missing variable, writing no PDF' {

        $mappingJson = '{ "Textfeld 1": { "variable": "SchoolName" } }'
        $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
            -Mapping $mappingJson -OutputDir $script:outDir

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike '*variable ''SchoolName''*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'exits 1 on an invalid per-field dateFormat before any PDF is written' {

        $mappingJson = '{ "Textfeld 1": { "column": "LangerText", "dateFormat": "Q" } }'
        $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
            -Mapping $mappingJson -OutputDir $script:outDir

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike '*invalid dateFormat*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'exits 1 naming the missing environment variable, writing no PDF' {

        # Zufälliger Name: garantiert nicht gesetzt (SetEnvironmentVariable(name, $null) würde
        # auf Windows einen leeren, an Kindprozesse vererbten Eintrag hinterlassen).
        $missingEnv = 'FILLPDF_TEST_MISSING_' + [guid]::NewGuid().ToString('N')
        $mappingJson = '{ "Textfeld 1": { "env": "' + $missingEnv + '" } }'
        $result = Invoke-FillPdf -Template $script:template -Data $script:dataPath `
            -Mapping $mappingJson -OutputDir $script:outDir

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike "*$missingEnv*"
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'writes 0 PDFs with a clean "Done: 0" for an empty -Data JSON array' {

        $mappingJson = '{ "Textfeld 1": "LangerText" }'
        $result = Invoke-FillPdf -Template $script:template -Data '[]' `
            -Mapping $mappingJson -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        ($result.Text -join "`n") | Should -BeLike '*Done: 0 PDF(s)*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'treats a single -Data JSON object as exactly one row' {

        $dataJson = '{"LangerText":"Solo","MarkierungHier":"/Yes","MarkierungDa":"/Off","ComicText":"Eins","Auswahl":"Eintrag2"}'
        $mappingJson = '{ "Textfeld 1": "LangerText", "Textfeld 2": "ComicText", "Kombinationsfeld 1": "Auswahl", "Markierfeld 1": "MarkierungHier", "Markierfeld 2": "MarkierungDa" }'
        $result = Invoke-FillPdf -Template $script:template -Data $dataJson `
            -Mapping $mappingJson -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        $pdfs = @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File)
        $pdfs.Count | Should -Be 1
        Get-PdfFieldValue -Path $pdfs[0].FullName -Field 'Textfeld 1' | Should -Be 'Solo'
    }

    It 'accepts hashtable rows as -Data' {

        $rows = @(@{ LangerText = 'Hash-Zeile'; MarkierungHier = '/Yes'; MarkierungDa = '/Off'; ComicText = 'Row'; Auswahl = 'Eintrag1' })
        $mappingObj = [ordered]@{
            'Textfeld 1' = 'LangerText'
            'Textfeld 2' = 'ComicText'
            'Markierfeld 1' = 'MarkierungHier'
            'Markierfeld 2' = 'MarkierungDa'
            'Kombinationsfeld 1' = 'Auswahl'
        }

        $result = Invoke-FillPdf -Template $script:template -Data $rows -Mapping $mappingObj `
            -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'Hash-Zeile'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
    }

    It 'formats a DateTime in object -Data per-field' {

        $rows = @([pscustomobject]@{ AusgDatum = [datetime]'2026-11-27' })
        $mappingObj = [ordered]@{ 'Textfeld 1' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' } }

        $result = Invoke-FillPdf -Template $script:template -Data $rows -Mapping $mappingObj `
            -OutputDir $script:outDir -NoFlatten

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be '27.11.2026'
    }
}
