#!/usr/bin/env pwsh
#Requires -Version 7.0

param(
    [string]$PdfPath,
    [string]$CsvPath,
    [string]$OutputDirectory,
    [string]$LibPath,
    [string]$CsvEncoding = 'utf-8',
    [switch]$Flatten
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

function Import-SemicolonCsv {
    param(
        [string]$Path,
        [string]$EncodingName
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        [Console]::Error.WriteLine("Error: file not found: $Path")
        exit 1
    }
    try {
        [void][System.Text.Encoding]::GetEncoding(1252)
    }
    catch {
        [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)
    }
    $encoding = [System.Text.Encoding]::GetEncoding($EncodingName)
    $lines = [System.IO.File]::ReadAllLines($Path, $encoding)
    $rows = @($lines | Where-Object { $_ -and $_.Trim() } | ConvertFrom-Csv -Delimiter ';')
    if ($rows.Count -eq 0) {
        throw "no data rows found in '$Path'"
    }
    return $rows
}

function Set-PdfFormFields {
    param(
        [string]$Path,
        [System.Collections.IDictionary]$Data,
        [string]$OutputPath,
        [bool]$FlattenFields
    )
    $fieldNames = @(Get-PdfFieldNames -Path $Path)
    $unknown = @($Data.Keys | Where-Object { $fieldNames -notcontains $_ })
    if ($unknown.Count -gt 0) {
        throw "field(s) not found in PDF: $($unknown | Sort-Object | Join-String -Separator ', ')"
    }

    $doc = [iText.Kernel.Pdf.PdfDocument]::new(
        [iText.Kernel.Pdf.PdfReader]::new($Path),
        [iText.Kernel.Pdf.PdfWriter]::new($OutputPath))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        if ($null -eq $form) { throw "No AcroForm found in '$Path'." }
        foreach ($key in $Data.Keys) {
            $field = $form.GetField([string]$key)
            if ($null -ne $field) {
                $value = [string]$Data[$key]
                # Checkbox/radio values in the CSV use PDF name notation ("/Yes", "/Off").
                # Strip the leading slash so the value matches the field's appearance states.
                if (([string]$field.GetFormType() -eq '/Btn') -and $value.StartsWith('/')) {
                    $value = $value.Substring(1)
                }
                [void]$field.SetValue($value)
            }
        }
        if ($FlattenFields) {
            $form.FlattenFields()
        }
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
    Set-PdfFormFields -Path $PdfPath -Data $data -OutputPath $outputPath -FlattenFields:$Flatten
    Write-Host "Row ${i}: filled $($data.Count) field(s), saved to '$outputPath'"
}
