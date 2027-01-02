# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

# Task 2 of docs/plans/output-file-name-template/plan.md: RED tests for the new
# functions/ConvertTo-SafeOutputPath.ps1. The dot-source is guarded so the RED state
# fails with "command not found" in the Its, not in BeforeAll.

BeforeAll {

    $script:functionPath = Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-SafeOutputPath.ps1'
    if (Test-Path -LiteralPath $script:functionPath) {

        . $script:functionPath
    }

    $script:root = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-safepath-test-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:root -Force | Out-Null
    $script:root = (Resolve-Path -LiteralPath $script:root).Path
}

AfterAll {

    Remove-Item -LiteralPath $script:root -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-SafeOutputPath' {

    It 'replaces path separators and invalid file name characters with underscores' {

        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'a/b\c..d:e'

        [System.IO.Path]::GetFileName($result) | Should -Be 'a_b_c..d_e.pdf'
        [System.IO.Path]::GetDirectoryName($result) | Should -Be $script:root
    }

    It 'replaces the full Windows invalid character set on every platform' {
        # Regression guard for the Ubuntu CI failure: [System.IO.Path]::GetInvalidFileNameChars()
        # is platform-dependent (on Linux only "\0" and "/"), so the function must use a fixed
        # Windows-strict set — otherwise ':' and friends survive sanitization off Windows.
        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'a:b*c?d"e<f>g|h'
        [System.IO.Path]::GetFileName($result) | Should -Be 'a_b_c_d_e_f_g_h.pdf'

        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name "a`tb"
        [System.IO.Path]::GetFileName($result) | Should -Be 'a_b.pdf'
    }

    It 'keeps a name that would traverse with .. as a single segment under the root' {

        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name '..\..\evil'

        [System.IO.Path]::GetDirectoryName($result) | Should -Be $script:root
        $rel = [System.IO.Path]::GetRelativePath($script:root, $result)
        $rel.StartsWith('..') | Should -Be $false
    }

    It 'trims leading and trailing whitespace and dots' {

        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name '  ..name..  '

        [System.IO.Path]::GetFileName($result) | Should -Be 'name.pdf'
    }

    It 'appends an underscore to Windows reserved device names' {

        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'CON' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'CON_.pdf'
        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'com1' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'com1_.pdf'
        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'LPT9.pdf' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'LPT9_.pdf'
    }

    It 'throws on an empty resolved name' {

        { ConvertTo-SafeOutputPath -OutputRoot $script:root -Name '' } | Should -Throw -ExpectedMessage '*empty*'
    }

    It 'throws on a whitespace-only resolved name' {

        { ConvertTo-SafeOutputPath -OutputRoot $script:root -Name '   ' } | Should -Throw -ExpectedMessage '*empty*'
    }

    It 'throws on a dots-only resolved name (..)' {

        { ConvertTo-SafeOutputPath -OutputRoot $script:root -Name '..' } | Should -Throw -ExpectedMessage '*empty*'
        { ConvertTo-SafeOutputPath -OutputRoot $script:root -Name '...' } | Should -Throw -ExpectedMessage '*empty*'
    }

    It 'throws when the name part exceeds 200 characters, without echoing the name' {

        $longName = 'geheimer-dateiname-' + ('x' * 220)

        $err = { ConvertTo-SafeOutputPath -OutputRoot $script:root -Name $longName } |
            Should -Throw -ExpectedMessage '*200*' -PassThru
        ($err.Exception.Message) | Should -Not -BeLike '*geheimer-dateiname*'
    }

    It 'accepts a name part of exactly 200 characters' {

        $name = 'a' * 200
        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name $name

        [System.IO.Path]::GetFileName($result) | Should -Be ($name + '.pdf')
    }

    It 'strips a trailing .pdf case-insensitively and appends .pdf exactly once' {

        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'report.pdf' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'report.pdf'
        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'report.PDF' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'report.pdf'
        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'report' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'report.pdf'
        (ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'report.txt' | ForEach-Object { [System.IO.Path]::GetFileName($_) }) | Should -Be 'report.txt.pdf'
    }

    It 'returns an absolute path directly under the resolved output root' {

        $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name 'Mustermann_Max-001'

        [System.IO.Path]::IsPathRooted($result) | Should -Be $true
        $result | Should -Be (Join-Path $script:root 'Mustermann_Max-001.pdf')
        $rel = [System.IO.Path]::GetRelativePath($script:root, $result)
        $rel | Should -Be 'Mustermann_Max-001.pdf'
    }

    It 'never returns a path outside the output root, whatever the name contains' {

        foreach ($name in @('..', '../x', 'a/../../b', '..\..\evil.pdf', 'C:\temp\evil', 'a:b', 'NUL')) {

            $threw = $false
            $result = $null
            try {
                $result = ConvertTo-SafeOutputPath -OutputRoot $script:root -Name $name
            }
            catch {
                # throwing (e.g. empty after sanitize) is also an acceptable refusal
                $threw = $true
            }
            if (-not $threw) {
                $rel = [System.IO.Path]::GetRelativePath($script:root, $result)
                ($rel.StartsWith('..') -or [System.IO.Path]::IsPathRooted($rel)) | Should -Be $false
                [System.IO.Path]::GetDirectoryName($result) | Should -Be $script:root
            }
        }
    }
}
