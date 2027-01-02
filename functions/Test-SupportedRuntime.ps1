# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Test-SupportedRuntime {
    <#
    .SYNOPSIS
        Prüft, ob die aktuelle .NET-Laufzeit von FillPDF unterstützt wird (ADR 0012).

    .DESCRIPTION
        Unterstützt sind PowerShell 7.6 LTS (.NET 10) und pwsh 7.7.1+ (.NET 11.0.1+).
        Genau .NET 11.0.0 (pwsh 7.7.0, coreclr 11.0.26.53018) wird abgelehnt: Dort
        miscompiliert der JIT den inline aufgerufenen Enum.Equals(object)-Aufruf in
        iText 9.8.1.1s LineRenderer.Layout, sodass SetValue nach genügend Layout-Aufrufen
        prozessweit mit NullReferenceException ausfällt (dotnet/runtime #133817; Analyse
        docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md). Der Fix (#137392)
        ist in .NET 11.0.1 enthalten; die Verifikation auf pwsh 7.7.1 / .NET 11.0.1
        (2026-12-15, docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md)
        war fehlerfrei. Die Mindestversion von PowerShell wird separat über
        #Requires -Version 7.6 in FillPdf.ps1 erzwungen.

    .PARAMETER FrameworkDescription
        Die zu prüfende Framework-Beschreibung. Standard: die der laufenden Prozesse
        ([System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription,
        z. B. '.NET 11.0.1'). Als Parameter, damit die Regel unit-testbar ist.

    .OUTPUTS
        [bool] $true, wenn die Laufzeit unterstützt ist, sonst $false.
    #>
    [CmdletBinding()]
    param(
        [string]$FrameworkDescription = [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription
    )

    return $FrameworkDescription -ne '.NET 11.0.0'
}
