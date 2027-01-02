# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

Describe 'Get-PdfFieldNames' {

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'Import-iText.ps1')
        [void](Import-iText)
        . (Join-Path $PSScriptRoot '..' 'functions' 'Get-PdfFieldNames.ps1')
    }

    It 'returns all field names of a PDF with an AcroForm, sorted alphabetically' {
        $names = @(Get-PdfFieldNames -Path (Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'))

        $names | Should -HaveCount 5
        $names | Should -Be @(
            'Kombinationsfeld 1'
            'Markierfeld 1'
            'Markierfeld 2'
            'Textfeld 1'
            'Textfeld 2'
        )
    }

    It 'returns an empty array for a PDF without an AcroForm' {
        $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("FillPDF_Test_" + [System.IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
        $pdfPath = Join-Path $tempDir 'NoForm.pdf'
        try {
            $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new($pdfPath))
            try {
                [void]$doc.AddNewPage()
            }
            finally {
                $doc.Close()
            }

            @(Get-PdfFieldNames -Path $pdfPath) | Should -Be @()
        }
        finally {
            Remove-Item -LiteralPath $tempDir -Recurse -Force
        }
    }
}
