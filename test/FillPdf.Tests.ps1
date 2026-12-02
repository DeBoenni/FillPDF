#Requires -Version 7.0

Describe 'FillPdf.ps1 entry point (process isolation)' {

    BeforeAll {

        $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
        $script:fillPdfPath = Join-Path $script:repoRoot 'FillPdf.ps1'
        $script:pwshExe = [Environment]::ProcessPath
        $script:template = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $script:dataPath = Join-Path $PSScriptRoot 'test-data' 'data.csv'
        $script:mappingPath = Join-Path $PSScriptRoot 'test-mapping' 'mapping.json'

        $script:templateNoten = Join-Path $PSScriptRoot 'pdf-templates' 'test_Notenzeugnis.pdf'
        $script:dataNoten = Join-Path $PSScriptRoot 'test-data' 'test_Notenzeugnis.xlsx'

        # iText laden, damit die Feldwerte der Ausgabedateien zurückgelesen werden können.
        . (Join-Path $script:repoRoot 'functions' 'Import-iText.ps1')
        [void](Import-iText)
        . (Join-Path $script:repoRoot 'functions' 'Get-PdfFieldNames.ps1')

        # Startet FillPdf.ps1 als untergeordneten pwsh-Prozess (wie der Smoke-Test) und liefert
        # Exitcode und konsolidierte Ausgabe zurück.
        function Invoke-FillPdfProcess {

            param(
                [string]$OutDir,
                [switch]$NoFlatten,
                [switch]$VerboseOutput
            )
            $arguments = @(
                '-NoProfile', '-File', $script:fillPdfPath,
                '-Template', $script:template,
                '-Data', $script:dataPath,
                '-Mapping', $script:mappingPath,
                '-OutputDir', $OutDir
            )
            if ($NoFlatten) { $arguments += '-NoFlatten' }
            if ($VerboseOutput) { $arguments += '-Verbose' }
            $text = @(& $script:pwshExe @arguments 2>&1 | ForEach-Object { [string]$_ })
            return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = $text }
        }

        # Startet FillPdf.ps1 mit beliebigen Argumenten als untergeordneten pwsh-Prozess.
        function Invoke-FillPdfRaw {

            param([string[]]$Arguments)
            $text = @(& $script:pwshExe @Arguments 2>&1 | ForEach-Object { [string]$_ })
            return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = $text }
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

    BeforeEach {

        $script:outDir = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-test-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:outDir -Force | Out-Null
    }

    AfterEach {

        Remove-Item -LiteralPath $script:outDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'relaunches itself in an isolated child process and fills the template' {

        $result = Invoke-FillPdfProcess -OutDir $script:outDir -NoFlatten -VerboseOutput

        ($result.Text -join "`n") | Should -BeLike '*relaunching in an isolated child process*'
        $result.ExitCode | Should -Be 0
        (Join-Path $script:outDir 'test_filled_1.pdf') | Should -Exist
    }

    It 'forwards -Verbose to the isolated run' {

        $result = Invoke-FillPdfProcess -OutDir $script:outDir -NoFlatten -VerboseOutput

        $result.ExitCode | Should -Be 0
        ($result.Text -join "`n") | Should -BeLike '*iText assemblies loaded*'
    }

    It 'does not relaunch when the process is already isolated (FILLPDF_ISOLATED=1)' {

        $previous = [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED')
        [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', '1')
        try {

            $result = Invoke-FillPdfProcess -OutDir $script:outDir -NoFlatten -VerboseOutput
        }
        finally {

            if ($null -eq $previous) { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $null) }
            else { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $previous) }
        }

        ($result.Text -join "`n") | Should -Not -BeLike '*relaunching in an isolated child process*'
        $result.ExitCode | Should -Be 0
        (Join-Path $script:outDir 'test_filled_1.pdf') | Should -Exist
    }

    It 'propagates the isolated run''s exit code and stderr message on failure' {

        $arguments = @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', (Join-Path $script:outDir 'missing.pdf'),
            '-Data', $script:dataPath,
            '-Mapping', $script:mappingPath,
            '-OutputDir', $script:outDir
        )
        $text = @(& $script:pwshExe @arguments 2>&1 | ForEach-Object { [string]$_ })

        $LASTEXITCODE | Should -Be 1
        ($text -join "`n") | Should -BeLike '*not found*'
    }

    It 'leaves no FILLPDF_ISOLATED behind in the calling process' {

        [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED') | Should -BeNullOrEmpty

        & $script:fillPdfPath -Template $script:template -Data $script:dataPath `
            -Mapping $script:mappingPath -OutputDir $script:outDir -NoFlatten *> $null

        $LASTEXITCODE | Should -Be 0
        [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED') | Should -BeNullOrEmpty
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

    It 'accepts -Mapping as a raw JSON string through the isolated relaunch' {

        $mappingJson = '{ "Textfeld 1": "LangerText", "Markierfeld 1": "MarkierungHier", "Markierfeld 2": "MarkierungDa", "Textfeld 2": "ComicText", "Kombinationsfeld 1": "Auswahl" }'
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $script:dataPath,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir,
            '-NoFlatten'
        )

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'ä ü ö é à hallööchen'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
    }

    It 'accepts -Data as a raw JSON string of rows and translates values via map to /Btn states' {

        $dataJson = '[{"LangerText":"Json Text","MarkierungHier":"ja","MarkierungDa":"nein","ComicText":"Pumuckl","Auswahl":"Eintrag1"}]'
        $mappingJson = '{ "Textfeld 1": "LangerText", "Textfeld 2": "ComicText", "Kombinationsfeld 1": "Auswahl", "Markierfeld 1": { "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }, "Markierfeld 2": { "column": "MarkierungDa", "map": { "ja": "/Yes", "nein": "/Off" } } }'
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $dataJson,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir,
            '-NoFlatten'
        )

        $result.ExitCode | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'Json Text'
        Get-PdfFieldValue -Path $pdf -Field 'Kombinationsfeld 1' | Should -Be 'Eintrag1'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 2' | Should -Be 'Off'
    }

    It 'accepts object -Mapping, -Data and -Variables in-process with FILLPDF_ISOLATED=1' {

        $rows = @([pscustomobject]@{ LangerText = 'Ada'; ComicText = 'Lovelace'; MarkierungHier = 'ja'; MarkierungDa = '/Off'; Auswahl = 'Eintrag2' })
        $mappingObj = [ordered]@{
            'Textfeld 1'         = @{ concat = @('LangerText', 'ComicText') }
            'Textfeld 2'         = @{ variable = 'Comic' }
            'Markierfeld 1'      = @{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } }
            'Markierfeld 2'      = 'MarkierungDa'
            'Kombinationsfeld 1' = @{ value = 'Eintrag1' }
        }

        $previous = [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED')
        [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', '1')
        try {
            & $script:fillPdfPath -Template $script:template -Data $rows -Mapping $mappingObj `
                -Variables @{ Comic = 'Grace' } -OutputDir $script:outDir -NoFlatten *> $null
        }
        finally {
            if ($null -eq $previous) { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $null) }
            else { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $previous) }
        }

        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'Ada Lovelace'
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 2' | Should -Be 'Grace'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 2' | Should -Be 'Off'
        Get-PdfFieldValue -Path $pdf -Field 'Kombinationsfeld 1' | Should -Be 'Eintrag1'
    }

    It 'Notenzeugnis end-to-end: per-field dateFormat, env source and map through the isolated child' {

        [Environment]::SetEnvironmentVariable('FILLPDF_TEST_DISTRICT', 'Testbezirk 42')
        try {
            $mappingJson = '{ "Datum": { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }, "Klasse": "Kl", "Informationen zur Schule": { "env": "FILLPDF_TEST_DISTRICT" }, "Beiblatt": { "column": "Beibl620", "map": { "ja": "/ja", "nein": "/nein" } } }'
            $result = Invoke-FillPdfRaw @(
                '-NoProfile', '-File', $script:fillPdfPath,
                '-Template', $script:templateNoten,
                '-Data', $script:dataNoten,
                '-Mapping', $mappingJson,
                '-OutputDir', $script:outDir,
                '-NoFlatten'
            )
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
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $script:dataPath,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir
        )

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike '*unknown key*spalte*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'exits 1 naming the missing variable, writing no PDF' {

        $mappingJson = '{ "Textfeld 1": { "variable": "SchoolName" } }'
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $script:dataPath,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir
        )

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike '*variable ''SchoolName''*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'exits 1 on an invalid per-field dateFormat before any PDF is written' {

        $mappingJson = '{ "Textfeld 1": { "column": "LangerText", "dateFormat": "Q" } }'
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $script:dataPath,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir
        )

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
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $script:dataPath,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir
        )

        $result.ExitCode | Should -Be 1
        ($result.Text -join "`n") | Should -BeLike "*$missingEnv*"
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'writes 0 PDFs with a clean "Done: 0" for an empty -Data JSON array' {

        $mappingJson = '{ "Textfeld 1": "LangerText" }'
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', '[]',
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir,
            '-NoFlatten'
        )

        $result.ExitCode | Should -Be 0
        ($result.Text -join "`n") | Should -BeLike '*Done: 0 PDF(s)*'
        @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File -ErrorAction SilentlyContinue) |
            Should -BeNullOrEmpty
    }

    It 'treats a single -Data JSON object as exactly one row' {

        $dataJson = '{"LangerText":"Solo","MarkierungHier":"/Yes","MarkierungDa":"/Off","ComicText":"Eins","Auswahl":"Eintrag2"}'
        $mappingJson = '{ "Textfeld 1": "LangerText", "Textfeld 2": "ComicText", "Kombinationsfeld 1": "Auswahl", "Markierfeld 1": "MarkierungHier", "Markierfeld 2": "MarkierungDa" }'
        $result = Invoke-FillPdfRaw @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $dataJson,
            '-Mapping', $mappingJson,
            '-OutputDir', $script:outDir,
            '-NoFlatten'
        )

        $result.ExitCode | Should -Be 0
        $pdfs = @(Get-ChildItem -LiteralPath $script:outDir -Filter '*.pdf' -File)
        $pdfs.Count | Should -Be 1
        Get-PdfFieldValue -Path $pdfs[0].FullName -Field 'Textfeld 1' | Should -Be 'Solo'
    }

    It 'accepts hashtable rows as -Data in-process with FILLPDF_ISOLATED=1' {

        $rows = @(@{ LangerText = 'Hash-Zeile'; MarkierungHier = '/Yes'; MarkierungDa = '/Off'; ComicText = 'Row'; Auswahl = 'Eintrag1' })
        $mappingObj = [ordered]@{
            'Textfeld 1' = 'LangerText'
            'Textfeld 2' = 'ComicText'
            'Markierfeld 1' = 'MarkierungHier'
            'Markierfeld 2' = 'MarkierungDa'
            'Kombinationsfeld 1' = 'Auswahl'
        }

        $previous = [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED')
        [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', '1')
        try {
            & $script:fillPdfPath -Template $script:template -Data $rows -Mapping $mappingObj `
                -OutputDir $script:outDir -NoFlatten *> $null
        }
        finally {
            if ($null -eq $previous) { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $null) }
            else { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $previous) }
        }

        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be 'Hash-Zeile'
        Get-PdfFieldValue -Path $pdf -Field 'Markierfeld 1' | Should -Be 'Yes'
    }

    It 'formats a DateTime in object -Data per-field through the isolated child (JSON round-trip)' {

        $rows = @([pscustomobject]@{ AusgDatum = [datetime]'2026-11-27' })
        $mappingObj = [ordered]@{ 'Textfeld 1' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' } }

        # Kein FILLPDF_ISOLATED: der Lauf relauncht sich selbst und serialisiert die Objekte
        # inline als JSON an den Kindprozess.
        & $script:fillPdfPath -Template $script:template -Data $rows -Mapping $mappingObj `
            -OutputDir $script:outDir -NoFlatten *> $null

        $LASTEXITCODE | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1' | Should -Be '27.11.2026'
    }

    It 'spills an oversized object -Mapping to a temp file + env var and cleans up after the run' {

        $payloadFilesBefore = @(Get-ChildItem -Path ([System.IO.Path]::GetTempPath()) -Filter 'fillpdf-payload-*' -File -ErrorAction SilentlyContinue).Count
        $mappingObj = [ordered]@{ 'Textfeld 1' = @{ value = ('x' * 40000) } }

        & $script:fillPdfPath -Template $script:template -Data $script:dataPath -Mapping $mappingObj `
            -OutputDir $script:outDir -NoFlatten *> $null

        $LASTEXITCODE | Should -Be 0
        $pdf = Join-Path $script:outDir 'test_filled_1.pdf'
        $pdf | Should -Exist
        (Get-PdfFieldValue -Path $pdf -Field 'Textfeld 1').Length | Should -Be 40000

        # Temp-Datei gelöscht, Umgebungsvariable im Aufrufer-Prozess entfernt.
        $payloadFilesAfter = @(Get-ChildItem -Path ([System.IO.Path]::GetTempPath()) -Filter 'fillpdf-payload-*' -File -ErrorAction SilentlyContinue).Count
        $payloadFilesAfter | Should -Be $payloadFilesBefore
        [Environment]::GetEnvironmentVariable('FILLPDF_JSON_MAPPING') | Should -BeNullOrEmpty
    }
}
