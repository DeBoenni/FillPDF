#!/usr/bin/env pwsh
#Requires -Version 7.0

param(
    [string]$PdfPath,
    [string]$CsvPath,
    [string]$OutputDirectory,
    [string]$LibPath,
    [string]$CsvEncoding = 'utf-8',
    [switch]$NoFlatten
)

$ErrorActionPreference = 'Stop'

# -------------------------------------------------------------------------------------------------------------------- #
# Test harness for functions\Import-iText.ps1: loads iText through Import-iText, fills
# test\test.pdf with each row of test\data.csv and writes one PDF per row to out\.
# CSV column names are translated to PDF field names through the mapping below (same
# direction as the planned mapping.json: PDF field name -> CSV column name); columns
# without a mapping entry are ignored.

$fieldToColumnMap = [ordered]@{
    'Textfeld 1'    = 'LangerText'
    'Markierfeld 1' = 'MarkierungHier'
    'Markierfeld 2' = 'MarkierungDa'
    'Textfeld 2'    = 'ComicText'
}

if (-not $PdfPath)         { $PdfPath = Join-Path $PSScriptRoot 'test.pdf' }
if (-not $CsvPath)         { $CsvPath = Join-Path $PSScriptRoot 'data.csv' }
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $PSScriptRoot '..' 'out' }

if (-not (Test-Path -LiteralPath $PdfPath -PathType Leaf)) {
    [Console]::Error.WriteLine("Error: file not found: $PdfPath")
    exit 1
}

. (Join-Path $PSScriptRoot '..' 'functions' 'Import-iText.ps1')
. (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-FieldMap.ps1')
. (Join-Path $PSScriptRoot '..' 'functions' 'Import-SemicolonCsv.ps1')
. (Join-Path $PSScriptRoot '..' 'functions' 'Set-PdfFormFields.ps1')
$loadedAssemblies = @(Import-iText -LibPath $LibPath)
if ($loadedAssemblies.Count -gt 0) {
    Write-Host "Import-iText loaded: $($loadedAssemblies -join ', ')"
}
else {
    Write-Host 'Import-iText: all iText assemblies were already loaded.'
}

# -------------------------------------------------------------------------------------------------------------------- #

function Get-PdfFieldNames {
    param([string]$Path)
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($Path))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        if ($null -eq $form) { return @() }
        return @($form.GetAllFormFields().Keys | Sort-Object)
    }
    finally {
        $doc.Close()
    }
}

# -------------------------------------------------------------------------------------------------------------------- #

$names = @(Get-PdfFieldNames -Path $PdfPath)
if ($names.Count -eq 0) {
    Write-Host "No form fields found in '$PdfPath'."
    exit 0
}

Write-Host "Form fields in '$PdfPath' ($($names.Count)):"
foreach ($name in $names) {
    Write-Host "  - $name"
}

$rows = Import-SemicolonCsv -Path $CsvPath -EncodingName $CsvEncoding
$stem = [System.IO.Path]::GetFileNameWithoutExtension($PdfPath)

if (-not (Test-Path -LiteralPath $OutputDirectory)) {
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
}
$outDir = (Resolve-Path -LiteralPath $OutputDirectory).Path

Write-Host "Detected following csv data: $($rows | ConvertTo-Json -Depth 4 -Compress)"

$i = 0
foreach ($row in $rows) {
    $i++
    $outputPath = Join-Path $outDir "${stem}_filled_${i}.pdf"
    $data = ConvertTo-FieldMap -Row $row -FieldToColumn $fieldToColumnMap
    Set-PdfFormFields -Path $PdfPath -Data $data -OutputPath $outputPath -FlattenFields:(-not $NoFlatten)
    Write-Host "Row ${i}: filled $($data.Count) field(s), saved to '$outputPath'"
}
