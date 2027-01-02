# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'functions' 'Import-iText.ps1')
    [void](Import-iText)
    . (Join-Path $PSScriptRoot '..' 'functions' 'Get-PdfFieldNames.ps1')
    . (Join-Path $PSScriptRoot '..' 'functions' 'Set-PdfFormFields.ps1')
    . (Join-Path $PSScriptRoot '..' 'functions' 'Import-SemicolonCsv.ps1')
    . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-DateString.ps1')
    . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-FieldMap.ps1')
    . (Join-Path $PSScriptRoot '..' 'functions' 'Update-ChoiceFieldAppearances.ps1')
}

Describe 'Set-PdfFormFields' {

    BeforeAll {
        $script:tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("FillPDF_Test_" + [System.IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
    }

    AfterAll {
        Remove-Item -LiteralPath $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'fills the given fields and writes the result to the output path' {
        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $outputPath = Join-Path $script:tempDir 'filled.pdf'
        $data = [ordered]@{
            'Textfeld 1'    = 'Hallöchen'
            'Textfeld 2'    = 'Donald Duck'
            'Markierfeld 1' = '/Yes'
            'Markierfeld 2' = '/Off'
        }

        Set-PdfFormFields -Path $pdfPath -Data $data -OutputPath $outputPath -FlattenFields:$false

        Test-Path -LiteralPath $outputPath -PathType Leaf | Should -BeTrue
        $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($outputPath))
        try {
            $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
            $form | Should -Not -BeNullOrEmpty
            $form.GetField('Textfeld 1').GetValue() | Should -Be 'Hallöchen'
            $form.GetField('Textfeld 2').GetValue() | Should -Be 'Donald Duck'
            $form.GetField('Markierfeld 1').GetValue() | Should -Be '/Yes'
            $form.GetField('Markierfeld 2').GetValue() | Should -Be '/Off'
        }
        finally {
            $doc.Close()
        }
    }

    It 'flattens the form fields when FlattenFields is set' {
        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $outputPath = Join-Path $script:tempDir 'flattened.pdf'
        $data = [ordered]@{ 'Textfeld 1' = 'Geplättet' }

        Set-PdfFormFields -Path $pdfPath -Data $data -OutputPath $outputPath -FlattenFields:$true

        @(Get-PdfFieldNames -Path $outputPath) | Should -Be @()
    }

    It 'flattens the form fields by default when FlattenFields is omitted' {
        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $outputPath = Join-Path $script:tempDir 'default_flattened.pdf'
        $data = [ordered]@{ 'Textfeld 1' = 'Standard' }

        Set-PdfFormFields -Path $pdfPath -Data $data -OutputPath $outputPath

        @(Get-PdfFieldNames -Path $outputPath) | Should -Be @()
    }

    It 'throws when a data key does not exist in the PDF' {
        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $outputPath = Join-Path $script:tempDir 'invalid.pdf'
        $data = [ordered]@{ 'Gibt es nicht' = 'Wert' }

        { Set-PdfFormFields -Path $pdfPath -Data $data -OutputPath $outputPath -FlattenFields:$false } |
            Should -Throw -ErrorId "field(s) not found in PDF: Gibt es nicht"
    }

    It 'does not modify the input PDF' {
        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $inputHashBefore = (Get-FileHash -LiteralPath $pdfPath -Algorithm SHA256).Hash
        $outputPath = Join-Path $script:tempDir 'unmodified_input.pdf'
        $data = [ordered]@{ 'Textfeld 1' = 'Unverändert' }

        Set-PdfFormFields -Path $pdfPath -Data $data -OutputPath $outputPath -FlattenFields:$false

        (Get-FileHash -LiteralPath $pdfPath -Algorithm SHA256).Hash | Should -Be $inputHashBefore
    }

    It 'throws and leaves the input untouched when OutputPath equals Path' {

        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        # Kopie im Temp-Dir: ein Regressionslauf darf niemals das Fixture zerstören
        $inputCopy = Join-Path $script:tempDir 'input_copy.pdf'
        Copy-Item -LiteralPath $pdfPath -Destination $inputCopy
        $hashBefore = (Get-FileHash -LiteralPath $inputCopy -Algorithm SHA256).Hash
        $data = [ordered]@{ 'Textfeld 1' = 'Kollision' }

        { Set-PdfFormFields -Path $inputCopy -Data $data -OutputPath $inputCopy -FlattenFields:$false } |
            Should -Throw -ErrorId "OutputPath must differ from Path: '$inputCopy' would overwrite the input PDF."

        (Get-FileHash -LiteralPath $inputCopy -Algorithm SHA256).Hash | Should -Be $hashBefore
        @(Get-PdfFieldNames -Path $inputCopy) | Should -Contain 'Textfeld 1'
    }

    It 'throws when OutputPath names the input PDF via a different spelling' {

        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $inputCopy = Join-Path $script:tempDir 'input_spelling.pdf'
        Copy-Item -LiteralPath $pdfPath -Destination $inputCopy
        $hashBefore = (Get-FileHash -LiteralPath $inputCopy -Algorithm SHA256).Hash
        # Dieselbe Datei über einen '..'-Umweg; GetFullPath normalisiert beide Pfade gleich
        $sameFileOtherSpelling = Join-Path $script:tempDir 'sub' '..' 'input_spelling.pdf'
        $data = [ordered]@{ 'Textfeld 1' = 'Kollision' }

        { Set-PdfFormFields -Path $inputCopy -Data $data -OutputPath $sameFileOtherSpelling -FlattenFields:$false } |
            Should -Throw -ErrorId "OutputPath must differ from Path: '$sameFileOtherSpelling' would overwrite the input PDF."

        (Get-FileHash -LiteralPath $inputCopy -Algorithm SHA256).Hash | Should -Be $hashBefore
    }

    It 'throws when OutputPath differs from Path only by letter case on Windows' -Skip:(-not $IsWindows) {

        $pdfPath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $inputCopy = Join-Path $script:tempDir 'input_case.pdf'
        Copy-Item -LiteralPath $pdfPath -Destination $inputCopy
        $hashBefore = (Get-FileHash -LiteralPath $inputCopy -Algorithm SHA256).Hash
        $upperSpelling = $inputCopy.ToUpperInvariant()
        $data = [ordered]@{ 'Textfeld 1' = 'Kollision' }

        { Set-PdfFormFields -Path $inputCopy -Data $data -OutputPath $upperSpelling -FlattenFields:$false } |
            Should -Throw -ErrorId "OutputPath must differ from Path: '$upperSpelling' would overwrite the input PDF."

        (Get-FileHash -LiteralPath $inputCopy -Algorithm SHA256).Hash | Should -Be $hashBefore
    }
}

Describe 'choice-field appearance baselines' {

    BeforeAll {

        # KeySet-walk pattern (no static [PdfName]:: access): x/y operands of the
        # first Td in the field's /AP /N stream, $null when the stream has none.
        function Get-AppearanceFirstTd {
            param([string]$PdfPath, [string]$FieldName)
            $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($PdfPath))
            try {
                $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
                $widget = @($form.GetField($FieldName).GetWidgets())[0]
                $ap = $null
                foreach ($k in $widget.GetPdfObject().KeySet()) {
                    if ("$k".TrimStart('/') -eq 'AP') { $ap = $widget.GetPdfObject().Get($k, $true) }
                }
                $n = $null
                foreach ($k in $ap.KeySet()) {
                    if ("$k".TrimStart('/') -eq 'N') { $n = $ap.Get($k, $true) }
                }
                $text = [System.Text.Encoding]::GetEncoding('ISO-8859-1').GetString($n.GetBytes($true))
                if ($text -match '(?<x>-?[\d.]+)\s+(?<y>-?[\d.]+)\s+Td') {
                    return @([double]$Matches.x, [double]$Matches.y)
                }
                return $null
            }
            finally { $doc.Close() }
        }

        function Get-WidgetHeight {
            param([string]$PdfPath, [string]$FieldName)
            $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($PdfPath))
            try {
                $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
                return @($form.GetField($FieldName).GetWidgets())[0].GetRectangle().ToRectangle().GetHeight()
            }
            finally { $doc.Close() }
        }

        # KeySet-walk: Eintrag $Name im PdfDictionary $Obj oder $null.
        function Get-PdfDictEntry($Obj, [string]$Name) {
            if ($null -eq $Obj) { return $null }
            foreach ($k in $Obj.KeySet()) {
                if ("$k".TrimStart('/') -eq $Name) { return $Obj.Get($k, $true) }
            }
            return $null
        }

        # x/y des ersten Td im page form XObject, dessen BBox mit $BBoxPrefix beginnt
        # (geglättete Ausgabe: die Appearance liegt als XObject im Seiteninhalt).
        function Get-FlattenedXObjectFirstTd {
            param([string]$PdfPath, [string]$BBoxPrefix)
            $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($PdfPath))
            try {
                $page = $doc.GetPage(1)
                $xo = Get-PdfDictEntry (Get-PdfDictEntry $page.GetPdfObject() 'Resources') 'XObject'
                if ($null -eq $xo) { return $null }
                foreach ($name in $xo.KeySet()) {
                    $o = $xo.Get($name, $true)
                    if ($o -isnot [iText.Kernel.Pdf.PdfStream]) { continue }
                    $bbox = "$(Get-PdfDictEntry $o 'BBox')"
                    if (-not $bbox.StartsWith($BBoxPrefix)) { continue }
                    $text = [System.Text.Encoding]::GetEncoding('ISO-8859-1').GetString($o.GetBytes($true))
                    if ($text -match '(?<x>-?[\d.]+)\s+(?<y>-?[\d.]+)\s+Td') {
                        return @([double]$Matches.x, [double]$Matches.y)
                    }
                }
                return $null
            }
            finally { $doc.Close() }
        }

        $script:notenzeugnis = Join-Path $PSScriptRoot 'pdf-templates' 'test_Notenzeugnis.pdf'
        $script:testPdf = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
        $script:combinationFields = Join-Path $PSScriptRoot 'pdf-templates' 'test_CombinationFields.pdf'

        $script:tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("FillPDF_Test_" + [System.IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
    }

    AfterAll {

        Remove-Item -LiteralPath $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'places the value of a short choice field inside the widget box' {

        $outputPath = Join-Path $script:tempDir 'halbjahr.pdf'
        Set-PdfFormFields -Path $script:notenzeugnis -Data @{ 'Halbjahr' = '2.' } -OutputPath $outputPath -FlattenFields:$false

        $td = Get-AppearanceFirstTd -PdfPath $outputPath -FieldName 'Halbjahr'
        $td | Should -Not -BeNullOrEmpty
        # widget is 14.17 pt tall; the centered baseline must be inside the box
        # (iText 9.8.1.1 currently writes -0.80591) and near the editor reference +3.18
        $td[1] | Should -BeGreaterOrEqual 0
        $td[1] | Should -BeGreaterOrEqual 2.5
        $td[1] | Should -BeLessOrEqual 4.5
    }

    It 'keeps the field value unchanged after repairing the appearance' {

        $outputPath = Join-Path $script:tempDir 'halbjahr_value.pdf'
        Set-PdfFormFields -Path $script:notenzeugnis -Data @{ 'Halbjahr' = '2.' } -OutputPath $outputPath -FlattenFields:$false

        $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($outputPath))
        try {
            $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
            $form.GetField('Halbjahr').GetValueAsString() | Should -Be '2.'
        }
        finally { $doc.Close() }
    }

    It 'does not modify correctly placed choice fields' {

        $outputPath = Join-Path $script:tempDir 'combobox_test.pdf'
        Set-PdfFormFields -Path $script:testPdf -Data @{ 'Kombinationsfeld 1' = 'Eintrag2' } -OutputPath $outputPath -FlattenFields:$false

        $td = Get-AppearanceFirstTd -PdfPath $outputPath -FieldName 'Kombinationsfeld 1'
        [math]::Abs($td[0] - 1.5) | Should -BeLessThan 0.01
        [math]::Abs($td[1] - 6.04) | Should -BeLessThan 0.01
    }

    It 'does not modify text field appearances' {

        $outputPath = Join-Path $script:tempDir 'klasse.pdf'
        Set-PdfFormFields -Path $script:notenzeugnis -Data @{ 'Klasse' = '3a' } -OutputPath $outputPath -FlattenFields:$false

        $td = Get-AppearanceFirstTd -PdfPath $outputPath -FieldName 'Klasse'
        [math]::Abs($td[0] - 22.08) | Should -BeLessThan 0.01
        [math]::Abs($td[1] - 4.21) | Should -BeLessThan 0.01
    }

    It 'centers every broken choice field of the CombinationFields height sweep' {

        # fixtures: one synthetic CSV row mapped onto the nine comboboxes of the sweep template
        $rows = @(Import-SemicolonCsv -Path (Join-Path $PSScriptRoot 'test-data' 'test_CombinationFields.csv'))
        $fieldToColumn = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'test-mapping' 'mapping_CombinationFields.json') -Raw | ConvertFrom-Json -AsHashtable
        $data = ConvertTo-FieldMap -Row $rows[0] -FieldToColumn $fieldToColumn

        $outputPath = Join-Path $script:tempDir 'combinationfields.pdf'
        Set-PdfFormFields -Path $script:combinationFields -Data $data -OutputPath $outputPath -FlattenFields:$false

        # sweep font is Segoe UI at 8 pt (/DA "/F2 8 Tf"); descriptor Ascent 1079 / Descent -250
        # -> line box L = (1079+250)*8/1000 = 10.632 pt, descent D = 250*8/1000 = 2 pt
        $lineBox = 10.632
        $descent = 2.0
        # widgets below the iText line box (~12.59 pt at 8 pt) come out negative and must be repaired
        $brokenFields = @('Kombinationsfeld 1', 'Kombinationsfeld 2', 'Kombinationsfeld 2_2', 'Kombinationsfeld 2_3', 'Kombinationsfeld 2_4', 'Kombinationsfeld 2_5')
        # taller widgets are placed correctly by iText (y = h - 12.59) and must stay untouched
        $healthyFields = @{ 'Kombinationsfeld 1_2' = 0.45685; 'Kombinationsfeld 1_3' = 3.31; 'Kombinationsfeld 1_4' = 1.91 }

        foreach ($name in $brokenFields) {
            $h = Get-WidgetHeight -PdfPath $outputPath -FieldName $name
            $expectedY = ($h - $lineBox) / 2 + $descent
            $td = Get-AppearanceFirstTd -PdfPath $outputPath -FieldName $name
            [math]::Abs($td[1] - $expectedY) | Should -BeLessThan 0.01 -Because "field '$name' (h=$h pt) must sit on the centered baseline"
        }
        foreach ($name in $healthyFields.Keys) {
            $td = Get-AppearanceFirstTd -PdfPath $outputPath -FieldName $name
            [math]::Abs($td[1] - $healthyFields[$name]) | Should -BeLessThan 0.01 -Because "field '$name' was already placed correctly and must stay untouched"
        }
    }

    It 'bakes the corrected baseline into the flattened output' {

        $outputPath = Join-Path $script:tempDir 'halbjahr_flattened.pdf'
        Set-PdfFormFields -Path $script:notenzeugnis -Data @{ 'Halbjahr' = '2.' } -OutputPath $outputPath -FlattenFields:$true

        # geglättet: die Appearance liegt als form XObject mit BBox 0 0 14.24 14.17 im Seiteninhalt
        $td = Get-FlattenedXObjectFirstTd -PdfPath $outputPath -BBoxPrefix '0 0 14.2'
        $td | Should -Not -BeNullOrEmpty
        $td[1] | Should -BeGreaterOrEqual 0
    }

    It 'leaves empty-valued choice fields valid' {

        $outputPath = Join-Path $script:tempDir 'halbjahr_empty.pdf'
        { Set-PdfFormFields -Path $script:notenzeugnis -Data @{ 'Halbjahr' = '  ' } -OutputPath $outputPath -FlattenFields:$false } |
            Should -Not -Throw

        $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($outputPath))
        try {
            $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
            $form | Should -Not -BeNullOrEmpty
            $form.GetField('Halbjahr') | Should -Not -BeNullOrEmpty
        }
        finally { $doc.Close() }
    }

    It 'repairs all four choice fields of the Notenzeugnis template' {

        $outputPath = Join-Path $script:tempDir 'notenzeugnis_alle.pdf'
        $data = [ordered]@{
            'Halbjahr'      = '2.'
            'Bezirk'        = 'Bezirk A'
            'Entscheidung'  = 'ja'
            'Fremdsprache'  = 'Englisch'
        }
        Set-PdfFormFields -Path $script:notenzeugnis -Data $data -OutputPath $outputPath -FlattenFields:$false

        foreach ($name in @('Halbjahr', 'Bezirk', 'Entscheidung', 'Fremdsprache')) {
            $td = Get-AppearanceFirstTd -PdfPath $outputPath -FieldName $name
            $td | Should -Not -BeNullOrEmpty -Because "field '$name' must have a text placement"
            $td[1] | Should -BeGreaterOrEqual 0 -Because "field '$name' must sit inside the widget box"
        }
    }
}

Describe 'Update-ChoiceFieldAppearances (direct calls)' {

    BeforeAll {

        $script:tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("FillPDF_Test_" + [System.IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
        $script:notenzeugnis = Join-Path $PSScriptRoot 'pdf-templates' 'test_Notenzeugnis.pdf'
        $script:combinationFields = Join-Path $PSScriptRoot 'pdf-templates' 'test_CombinationFields.pdf'
    }

    AfterAll {

        Remove-Item -LiteralPath $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'repairs the four Notenzeugnis choice fields in one pass and counts them' {

        $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($script:notenzeugnis))
        try {
            $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
            [void]$form.GetField('Halbjahr').SetValue('2.')
            [void]$form.GetField('Bezirk').SetValue('Bezirk A')
            [void]$form.GetField('Entscheidung').SetValue('ja')
            [void]$form.GetField('Fremdsprache').SetValue('Englisch')

            Update-ChoiceFieldAppearances -Form $form | Should -Be 4
            # idempotent: zweiter Pass auf demselben Dokument patcht nichts mehr
            Update-ChoiceFieldAppearances -Form $form | Should -Be 0
        }
        finally { $doc.Close() }
    }

    It 'is idempotent — a second repair pass patches nothing, also over the CombinationFields sweep' {

        $rows = @(Import-SemicolonCsv -Path (Join-Path $PSScriptRoot 'test-data' 'test_CombinationFields.csv'))
        $fieldToColumn = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'test-mapping' 'mapping_CombinationFields.json') -Raw | ConvertFrom-Json -AsHashtable
        $data = ConvertTo-FieldMap -Row $rows[0] -FieldToColumn $fieldToColumn
        $outputPath = Join-Path $script:tempDir 'combinationfields_twice.pdf'
        Set-PdfFormFields -Path $script:combinationFields -Data $data -OutputPath $outputPath -FlattenFields:$false

        $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($outputPath))
        try {
            $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
            # sechs Widgets des Sweeps liegen unterhalb der iText-Zeilenbox und wurden repariert;
            # ein zweiter Pass darf auch bei den zwei sub-line-box-Widgets (zentrierte Grundlinie
            # bleibt negativ) nichts mehr ändern
            Update-ChoiceFieldAppearances -Form $form | Should -Be 0
        }
        finally { $doc.Close() }
    }
}
