# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.6

BeforeAll {

    $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
    $script:template = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'

    # iText über den Standard-lib-Ordner laden, damit der AssemblyResolve-Fallback
    # registriert ist und die echten Abhängigkeiten verfügbar sind.
    . (Join-Path $script:repoRoot 'functions' 'Import-iText.ps1')
    [void](Import-iText)

    # Prozessweiten Zustand des Fallback-Handlers sichern: Tests mit eigenem -LibPath
    # überschreiben die AppDomain-Daten, stellen sie hiermit wieder her.
    $script:savedMap = [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyMap')
    $script:savedRoot = [System.AppDomain]::CurrentDomain.GetData('FillPDF_AssemblyMapRoot')

    function Restore-AssemblyResolveState {
        [System.AppDomain]::CurrentDomain.SetData('FillPDF_AssemblyMap', $script:savedMap)
        [System.AppDomain]::CurrentDomain.SetData('FillPDF_AssemblyMapRoot', $script:savedRoot)
    }
}

AfterAll {
    Restore-AssemblyResolveState
}

Describe 'Import-iText -LibPath (CWE-427)' {

    BeforeEach {
        $script:tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('fillpdf-importitext-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:tempRoot | Out-Null
    }

    AfterEach {
        Restore-AssemblyResolveState
        Remove-Item -LiteralPath $script:tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'validates -LibPath literally: a wildcard pattern that matches an existing directory must be rejected' {

        # CWE-427/Regression: -LibPath ist ein Aufrufer-Parameter (Trust Boundary) und darf
        # keine Wildcard-Auswertung erfahren. "w<g>[d]" existiert als Literalstring nicht,
        # matcht als Wildcard aber das vorhandene Verzeichnis "w<g>d".
        $g = [guid]::NewGuid().ToString('N').Substring(0, 8)
        New-Item -ItemType Directory -Path (Join-Path $script:tempRoot "w${g}d") | Out-Null
        $wildcardPath = Join-Path $script:tempRoot "w${g}[d]"

        Test-Path -LiteralPath $wildcardPath | Should -Be $false
        try {
            { Import-iText -LibPath $wildcardPath } | Should -Throw -ExpectedMessage '*not found*'
        } finally {
            Restore-AssemblyResolveState
        }
    }

    It 'does not let the AssemblyResolve fallback load a planted DLL from a scanned directory' {

        # CWE-427/Regression: eine in einen gescannten Ordner gepflanzte DLL darf nicht
        # per LoadFrom geladen werden, sobald die Laufzeit eine passende Assembly anfordert.
        $marker = Join-Path $script:tempRoot 'PWNED.txt'
        $evilDll = Join-Path $script:tempRoot 'evil.dll'
        $evilSrc = 'public class Evil { public static void Pwn() { System.IO.File.WriteAllText(@"@MARKER@", "pwned"); } }' -replace '@MARKER@', $marker
        Add-Type -OutputAssembly $evilDll -TypeDefinition $evilSrc

        $pkgDir = Join-Path $script:tempRoot 'fakeLib' 'AAA.Evil.1.0' 'lib' 'netstandard2.0'
        New-Item -ItemType Directory -Path $pkgDir | Out-Null
        Copy-Item -LiteralPath $evilDll -Destination (Join-Path $pkgDir 'evil.dll')

        try {
            Import-iText -LibPath (Join-Path $script:tempRoot 'fakeLib') | Out-Null
            { [void][System.Reflection.Assembly]::Load('Evil') } | Should -Throw
        } finally {
            Restore-AssemblyResolveState
        }
        Test-Path -LiteralPath $marker | Should -Be $false
    }

    It 'still resolves the real iText dependencies through the fallback handler in a fresh process' {

        # Characterization/Guard: im Kindprozess mit Standard-lib muss der Fallback-Handler
        # die echten Nicht-iText-Abhängigkeiten (z. B. Microsoft.Extensions.*) aus lib\ liefern.
        $code = @"
`$ErrorActionPreference = 'Stop'
. '$script:repoRoot\functions\Import-iText.ps1'
. '$script:repoRoot\functions\Get-PdfFieldNames.ps1'
Import-iText | Out-Null
`$f = @(Get-PdfFieldNames -Path '$script:template')
if (`$f.Count -eq 0) { exit 1 }
"@
        & pwsh -NoProfile -Command $code
        $LASTEXITCODE | Should -Be 0
    }
}
