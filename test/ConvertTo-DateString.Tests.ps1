# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

# Ported from feature/date-format-parameter @ 7665628 (docs/plans/extended-mapping/plan.md,
# Task 2). The invalid-format message now says dateFormat instead of -DateFormat: on this
# branch there is no global -DateFormat — the per-field dateFormat in the mapping is the
# only date mechanism (ADR 0007).

Describe 'ConvertTo-DateString' {

    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'functions' 'ConvertTo-DateString.ps1')
    }

    It 'converts a null value to an empty string' {

        ConvertTo-DateString -Value $null -Format 'dd.MM.yyyy' | Should -Be ''
    }

    It 'formats a DateTime value with the given format' {

        ConvertTo-DateString -Value ([datetime]'2026-11-27') -Format 'dd.MM.yyyy' |
            Should -Be '27.11.2026'
    }

    It 'formats a DateTimeOffset value with the given format' {

        $value = [datetimeoffset]::new(2000, 1, 1, 0, 0, 0, [timespan]::Zero)
        ConvertTo-DateString -Value $value -Format 'dd.MM.yyyy' | Should -Be '01.01.2000'
    }

    It 'drops the time component with a date-only format' {

        ConvertTo-DateString -Value ([datetime]'2026-11-27 14:30') -Format 'dd.MM.yyyy' |
            Should -Be '27.11.2026'
    }

    It 'keeps the time component when the format includes it' {

        ConvertTo-DateString -Value ([datetime]'2026-11-27 14:30') -Format 'dd.MM.yyyy HH:mm' |
            Should -Be '27.11.2026 14:30'
    }

    It 'formats with the invariant culture even when CurrentCulture uses another date separator' {

        $previous = [cultureinfo]::CurrentCulture
        [cultureinfo]::CurrentCulture = [cultureinfo]::GetCultureInfo('de-DE')
        try {

            # '/' is the culture-sensitive date separator in de-DE; with the invariant
            # culture it must stay a literal slash.
            ConvertTo-DateString -Value ([datetime]'2026-11-27') -Format 'dd/MM/yyyy' |
                Should -Be '27/11/2026'
        }
        finally {

            [cultureinfo]::CurrentCulture = $previous
        }
    }

    It 'passes a non-date value through as [string]' {

        ConvertTo-DateString -Value 42 -Format 'dd.MM.yyyy' | Should -Be '42'
    }

    It 'passes a date-looking string through unchanged even with a format' {

        ConvertTo-DateString -Value '27.11.2026' -Format 'dd.MM.yyyy' | Should -Be '27.11.2026'
    }

    It 'keeps the legacy [string] conversion for a DateTime when the format is empty' {

        $value = [datetime]'2026-11-27'
        ConvertTo-DateString -Value $value -Format '' | Should -Be ([string]$value)
    }

    It 'throws a clean error naming dateFormat for an invalid format, without field values' {

        $message = $null
        try {

            ConvertTo-DateString -Value ([datetime]'2026-11-27 14:30') -Format 'Q' | Out-Null
        }
        catch {

            $message = $_.Exception.Message
        }

        $message | Should -BeLike "*invalid dateFormat 'Q'*"
        # Fehlermeldungen dürfen keine Feldwerte enthalten (security-checklist).
        $message | Should -Not -BeLike '*14:30*'
    }
}
