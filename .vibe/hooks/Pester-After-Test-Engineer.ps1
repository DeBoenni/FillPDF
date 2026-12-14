# post_agent hook (match = "test-engineer"): run the Pester suite after every
# test-engineer subagent turn and surface the counts as a system message.
# The hook process is spawned fresh per event, so the suite runs in a fresh pwsh —
# this is the process isolation ADR 0004/0006 require (long-lived sessions can hit
# the iText SetValue NREs). -Output None keeps stdout clean for the hook response.
$ErrorActionPreference = 'Stop'
# -------------------------------------------------------------------------------------------------------------------- #

try {
    $null = [Console]::In.ReadToEnd()
    Import-Module Pester -RequiredVersion 5.7.1
    $r = Invoke-Pester -Path ./test -PassThru -Output None
    $msg = "Pester after test-engineer turn: passed=$($r.PassedCount) failed=$($r.FailedCount) skipped=$($r.SkippedCount) total=$($r.TotalCount)"
    if ($r.FailedCount -gt 0) {
        $msg += ' — failing tests listed in the subagent session log'
    }
    @{ system_message = $msg } | ConvertTo-Json -Compress
} catch {
    @{ system_message = "Pester after test-engineer turn: could not run ($($_.Exception.Message))" } |
        ConvertTo-Json -Compress
}

exit 0
