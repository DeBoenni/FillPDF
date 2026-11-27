#Requires -Version 7.0

BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'functions' 'Import-iText.ps1')
    [void](Import-iText)
    . (Join-Path $PSScriptRoot '..' 'functions' 'Get-PdfFieldNames.ps1')
    . (Join-Path $PSScriptRoot '..' 'functions' 'Set-PdfFormFields.ps1')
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
}
