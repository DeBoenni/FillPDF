# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Get-PdfFieldNames {
    <#
    .SYNOPSIS
        Gibt die Namen aller AcroForm-Felder einer PDF-Datei sortiert zurück.

    .DESCRIPTION
        Öffnet die PDF-Datei nur lesend über iText, liest deren AcroForm aus und
        gibt die Formularfeldnamen alphabetisch sortiert zurück. Setzt voraus,
        dass die iText-Assemblies zuvor geladen wurden (Import-iText.ps1
        dot-sourcen und Import-iText aufrufen).

    .PARAMETER Path
        Pfad zur PDF-Datei.

    .OUTPUTS
        Die sortierten Formularfeldnamen. Ein leeres Array, wenn die PDF kein
        AcroForm enthält.
    #>
    [CmdletBinding()]
    param(
        [string]$Path
    )

    $pdfDocument = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($Path))

    try {
        $acroForm = [iText.Forms.PdfAcroForm]::GetAcroForm($pdfDocument, $false)
        if ($null -eq $acroForm) {
            return @()
        }
        return @($acroForm.GetAllFormFields().Keys | Sort-Object)
    }
    finally {
        $pdfDocument.Close()
    }
}
