# pre_tool hook on the shell tools (bash, git_bash, process_start) for git commands.
# Rules (AGENTS.md "Git" + Definition of Done "human approval before merge"):
#   - git commit: refuse when the staged file list contains out/, *.nupkg, *.log,
#     or PDFs / data files (csv, xlsx) outside test/ — fixtures under test/ stay allowed;
#   - git push: refuse pushes whose refspec targets master — master is only updated via
#     a PR with human approval.
# Payload: JSON on stdin with tool_input.command; deny = exit 0 + JSON on stdout.
# The script runs in the session cwd (the repo root) and inspects the real index.
$ErrorActionPreference = 'Stop'
try {
    $payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
    $cmd = [string]$payload.tool_input.command
    $deny = $null

    if ($cmd -match '(?i)\bgit\s+push\b[^|;&]*\bmaster\b') {
        $deny = 'pushing to master is not allowed; open a pull request and get human approval before merge'
    } elseif ($cmd -match '(?i)\bgit\s+commit\b') {
        $staged = @(git diff --cached --name-only 2>$null)
        foreach ($path in $staged) {
            $p = $path -replace '/', [IO.Path]::DirectorySeparatorChar
            $isFixture = $p -match '^(?i)test[/\\]'
            if (($p -match '(?i)^out[/\\]') -or
                ($p -match '(?i)\.(nupkg|log)$') -or
                (-not $isFixture -and $p -match '(?i)\.(pdf|csv|xlsx)$')) {
                $deny = "staged file '$path' must not be committed (out/, *.nupkg, logs, real PDFs/data files; only synthetic fixtures under test/ are allowed)"
                break
            }
        }
    }
    if ($deny) {
        @{ decision = 'deny'; reason = $deny } | ConvertTo-Json -Compress
    }
} catch {
    # Fail open: a broken guard must not block the turn.
}
exit 0
