# pre_tool guard for the shell tools (bash, git_bash, process_start). pre_tool sees
# the calls of the main agent AND of every spawned subagent, so this guard applies to
# the whole session tree. Denies commands the project forbids:
#   - force pushes
#   - patching vendored packages in lib/ in place (ADR 0001: replace whole packages)
#   - Invoke-Expression / iex on anything (security checklist: data is never code)
#   - Install-Module (ADR 0003: FillPDF never installs/updates modules itself)
#   - rm -rf of the working tree / root / everything
# Payload: JSON on stdin with tool_input.command; deny = exit 0 + {"decision":"deny",...}.
$ErrorActionPreference = 'Stop'
# -------------------------------------------------------------------------------------------------------------------- #

try {
    $payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
    $cmd = [string]$payload.tool_input.command
    $deny = $null
    switch -Regex ($cmd) {
        '(?i)git\s+push\b.*(--force|(^|\s)-f\b)' {
            $deny = 'force push is not allowed in this project'
            break
        }
        '(?i)\bInvoke-Expression\b' {
            $deny = 'Invoke-Expression is forbidden: input data is never evaluated as code (security checklist)'
            break
        }
        '(?i)(^|[;&|])\s*iex(\s|$)' {
            $deny = 'Invoke-Expression is forbidden: input data is never evaluated as code (security checklist)'
            break
        }
        '(?i)\bInstall-Module\b' {
            $deny = 'FillPDF never installs or updates modules itself (ADR 0003); install ImportExcel manually if needed'
            break
        }
        '(?i)\b(cp|copy|move|mv|rm|del|rd|rmdir|erase|echo|set-content|out-file|tee|add-content)\b[^|;&]*\blib[/\\]' {
            $deny = 'lib/ is vendored and read-only: replace whole NuGet packages, never patch files in place (ADR 0001)'
            break
        }
        '(?i)\brm\s+(-[a-z]*[rf][a-z]*\s+)+(\.|\*|/|~|--no-preserve-root)\s*$' {
            $deny = 'refusing recursive/force delete of the working tree root or everything'
            break
        }
        '(?i)\brm\b[^|;&]*--no-preserve-root' {
            $deny = 'refusing rm --no-preserve-root'
            break
        }
    }
    if ($deny) {
        @{ decision = 'deny'; reason = $deny } | ConvertTo-Json -Compress
    }
} catch {
    # Fail open: a broken guard must not block the turn.
}

exit 0
