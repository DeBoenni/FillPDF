#!/usr/bin/env pwsh

[string]$PdfPath = 
[string]$CsvPath = 
[string]$OutputDirectory = 
[string]$LibPath = 
[string]$CsvEncoding = 'utf-8'
[switch]$Flatten

$ErrorActionPreference = 'Stop'

# -------------------------------------------------------------------------------------------------------------------- #

if (-not (Test-Path -LiteralPath $PdfPath -PathType Leaf)) {
    [Console]::Error.WriteLine("Error: file not found: $PdfPath")
    exit 1
}

if (-not (Test-Path -LiteralPath $LibPath -PathType Container)) {
    throw "Library folder not found: '$LibPath'. Run Install-Dependencies.ps1 first."
}

# -------------------------------------------------------------------------------------------------------------------- #

if (-not (Test-Path -LiteralPath $LibPath -PathType Container)) {
    throw "Library folder not found: '$LibPath'. Expected local NuGet layout, e.g. '$LibPath\itext.9.8.1.1\lib\netstandard2.0\*.dll'"
}

$runtimeMajor = [Environment]::Version.Major
$tfmOrder = @()
for ($m = $runtimeMajor; $m -ge 6; $m--) { $tfmOrder += "net$m.0" }
$tfmOrder += @('netstandard2.0', 'net461')

$script:pdfDllIndex = @{}
$packageDlls = Get-ChildItem -LiteralPath $LibPath -Recurse -Filter '*.dll' |
    Where-Object { $_.FullName -match '[\\/]lib[\\/][^\\/]+[\\/]' }
foreach ($group in ($packageDlls | Group-Object { $_.Name.ToLowerInvariant() })) {
    $chosen = $null
    foreach ($tfm in $tfmOrder) {
        $hit = $group.Group | Where-Object { $_.FullName -match "[\\/]lib[\\/]$([regex]::Escape($tfm))[\\/]" } | Select-Object -First 1
        if ($hit) { $chosen = $hit; break }
    }
    if (-not $chosen) { $chosen = $group.Group | Select-Object -First 1 }
    $script:pdfDllIndex[$group.Name] = $chosen.FullName
}

if (-not ($script:pdfDllIndex.Values | Where-Object { $_ -match 'itext\.kernel\.dll|(^|[\\/])itext\.dll' })) {
    throw "No iText assemblies found under '$LibPath'. Expected e.g. '$LibPath\itext.9.8.1.1\lib\netstandard2.0\itext.kernel.dll'"
}

[AppDomain]::CurrentDomain.add_AssemblyResolve([System.ResolveEventHandler] {
    param($sender, $args)
    $key = ([System.Reflection.AssemblyName]$args.Name).Name + '.dll'
    $path = $script:pdfDllIndex[$key.ToLowerInvariant()]
    if ($path) { return [System.Reflection.Assembly]::LoadFrom($path) }
    return $null
})

foreach ($path in ($script:pdfDllIndex.Values | Sort-Object)) {
    $simpleName = [IO.Path]::GetFileNameWithoutExtension($path)
    $alreadyLoaded = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq $simpleName }
    if (-not $alreadyLoaded) {
        Add-Type -Path $path
    }
}

# -------------------------------------------------------------------------------------------------------------------- #

function Get-PdfFieldNames {
    param([string]$Path)
    $doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($Path))
    try {
        $form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
        if ($null -eq $form) { return @() }
        return @($form.GetFormFields().Keys | Sort-Object)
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

function ConvertTo-FieldMap {
    param([pscustomobject]$Row)
    $map = [ordered]@{}
    foreach ($prop in $Row.PSObject.Properties) {
        if ($null -eq $prop.Value) { $map[$prop.Name] = '' } else { $map[$prop.Name] = [string]$prop.Value }
    }
    return $map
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
                [void]$field.SetValue([string]$Data[$key])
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

$names = @(Get-PdfFieldNames -Path $PdfPath)
if ($names.Count -eq 0) {
    Write-Host "No form fields found in '$PdfPath'."
    exit 0
}

if (-not $CsvPath) {
    Write-Host "Form fields in '$PdfPath' ($($names.Count)):"
    foreach ($name in $names) {
        Write-Host "  - $name"
    }
    exit 0
}

$rows = Import-SemicolonCsv -Path $CsvPath -EncodingName $CsvEncoding
$stem = [System.IO.Path]::GetFileNameWithoutExtension($PdfPath)
if ($OutputDirectory) {
    if (-not (Test-Path -LiteralPath $OutputDirectory)) {
        New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    }
    $outDir = (Resolve-Path -LiteralPath $OutputDirectory).Path
}
else {
    $outDir = (Get-Item -LiteralPath $PdfPath).DirectoryName
}

Write-Host "Detected following csv data: $($rows | ConvertTo-Json -Depth 4 -Compress)"

$i = 0
foreach ($row in $rows) {
    $i++
    $outputPath = Join-Path $outDir "${stem}_filled_${i}.pdf"
    $data = ConvertTo-FieldMap -Row $row
    Set-PdfFormFields -Path $PdfPath -Data $data -OutputPath $outputPath -FlattenFields:$Flatten
    Write-Host "Row ${i}: filled $($data.Count) field(s), saved to '$outputPath'"
}