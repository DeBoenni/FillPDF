# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.6

# Tests for functions/Test-SupportedRuntime.ps1 (ADR 0012): the supported-runtime check
# that rejects exactly .NET 11.0.0 (pwsh 7.7.0, the JIT-miscompiling runtime) while
# keeping .NET 10 (pwsh 7.6 LTS) and .NET 11.0.1+ (pwsh 7.7.1+) valid.

Describe 'Test-SupportedRuntime' {

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'Test-SupportedRuntime.ps1')
    }

    It 'rejects exactly .NET 11.0.0 (pwsh 7.7.0, the broken runtime)' {
        Test-SupportedRuntime -FrameworkDescription '.NET 11.0.0' | Should -Be $false
    }

    It 'accepts .NET 10 (pwsh 7.6 LTS)' {
        Test-SupportedRuntime -FrameworkDescription '.NET 10.0.9' | Should -Be $true
    }

    It 'accepts .NET 11.0.1+ (pwsh 7.7.1+, contains the #137392 fix)' {
        Test-SupportedRuntime -FrameworkDescription '.NET 11.0.1' | Should -Be $true
        Test-SupportedRuntime -FrameworkDescription '.NET 11.0.2' | Should -Be $true
    }

    It 'accepts future major runtimes (.NET 12+)' {
        Test-SupportedRuntime -FrameworkDescription '.NET 12.0.0' | Should -Be $true
    }

    It 'does not reject near-miss descriptions of the broken runtime' {
        Test-SupportedRuntime -FrameworkDescription '.NET 11.0.0-rc.1' | Should -Be $true
        Test-SupportedRuntime -FrameworkDescription '.NET 11.0.10' | Should -Be $true
    }

    It 'accepts the live runtime of the test process by default' {
        Test-SupportedRuntime | Should -Be $true
    }
}
