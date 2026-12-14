#Requires -Version 7.0

# Purpose of this file — it guards the project's Vibe configuration, not the product code:
#
# Part 1 (drift/consistency): the files under .vibe/ must stay consistent with each other and
# with AGENTS.md — every persona .md has a matching .toml subagent profile whose instructions
# point back at the .md, every command in .vibe/hooks.toml references a helper script that
# exists, and AGENTS.md names every spawnable subagent. Vibe only reports a broken agent or
# hook file as a startup warning (easy to miss), and hooks fail open at runtime, so a rename or
# a bad reference would otherwise surface late and silently. These tests make tampering fail
# loudly in the normal Pester run.
#
# Part 2 (hook behavior): the hook scripts under .vibe/hooks/ contain real security-relevant
# logic (the shell guard's deny/allow matrix). Each script is fed a sample JSON payload on
# stdin exactly as Vibe delivers it, and its stdout is asserted: deny + reason for forbidden
# commands, silent pass-through for allowed ones, verdict notices for review reports, branch
# context for session start.
#
# Run like every suite in this repo: pin Pester and use a fresh pwsh process —
#   pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test/Vibe-Config.Tests.ps1 -Output Detailed"
# (fresh process per ADR 0004/0006: long-lived sessions can hit the iText SetValue NREs).
#
# The .vibe/ directory is optional: not every developer uses the Vibe setup. When .vibe/ is
# absent (e.g. an export of the repo without the AI configuration), this file registers
# zero tests at discovery time instead of failing. To skip these tests while .vibe/ is
# present, run the suite with -ExcludePath (see docs/testing.md):
#   Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1'

if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot '..' '.vibe'))) {
    return
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:vibeDir = Join-Path $script:repoRoot '.vibe'
    $script:agentsDir = Join-Path $script:vibeDir 'agents'
    $script:hooksDir = Join-Path $script:vibeDir 'hooks'
    $script:hooksTomlPath = Join-Path $script:vibeDir 'hooks.toml'
    $script:agentsMdPath = Join-Path $script:repoRoot 'AGENTS.md'

    # Run a hook helper script the way Vibe does: JSON payload on stdin, capture stdout.
    function Invoke-HookScript {
        param([string]$Path, [string]$Payload)
        $out = $Payload | & pwsh -NoProfile -File $Path 2>$null
        return ($out -join "`n").Trim()
    }

    function New-ToolHookPayload {
        param([string]$Command)
        return (@{ hook_event_name = 'pre_tool'; tool_name = 'file_system.bash'; tool_input = @{ command = $Command } } |
            ConvertTo-Json -Compress -Depth 5)
    }

    function New-SpawnHookPayload {
        param([string]$ConfigName, [string]$Message)
        $ti = @{}
        if ($ConfigName) { $ti['config_name'] = $ConfigName }
        if ($Message) { $ti['message'] = $Message }
        return (@{ hook_event_name = 'pre_tool'; tool_name = 'agents_spawn'; tool_input = $ti } |
            ConvertTo-Json -Compress -Depth 5)
    }

    # Extract repo-relative path tokens from a markdown blob: backticked, no whitespace,
    # no placeholders (<...>), and either containing '/' or ending in a real file extension
    # (a word char before the dot, so a bare ".md" is ignored). Full commands in backticks
    # contain spaces and are ignored; only plain path tokens are returned.
    function Get-PathTokens {
        param([string]$Content)
        return [regex]::Matches($Content, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value } |
            Where-Object { $_ -notmatch '\s' -and $_ -notmatch '[<>]' -and
                ($_.Contains('/') -or $_ -match '\w\.\w{2,5}$') }
    }

    # A named path passes when it exists in the working tree OR is a gitignored ephemeral
    # path (e.g. graphify-out/, which only exists after a graphify run in this session).
    function Get-MissingPathTokens {
        param([string]$Content)
        $gitignoreRaw = Get-Content -LiteralPath (Join-Path $script:repoRoot '.gitignore') -Raw
        $missing = @()
        foreach ($t in (Get-PathTokens -Content $Content)) {
            $rel = $t -replace '[\\/]$', ''
            $abs = Join-Path $script:repoRoot ($rel -replace '/', [IO.Path]::DirectorySeparatorChar)
            $exists = Test-Path -LiteralPath $abs
            $ignored = $gitignoreRaw -match [regex]::Escape($rel)
            if (-not $exists -and -not $ignored) { $missing += $t }
        }
        return $missing
    }
}

Describe '.vibe agent subagent profiles' {

    BeforeAll {
        $script:personas = Get-ChildItem -LiteralPath $script:agentsDir -Filter '*.md' |
            ForEach-Object { $_.BaseName }
    }

    It 'ships a TOML subagent profile next to each markdown persona' {
        $script:personas | Should -Not -BeNullOrEmpty
        foreach ($persona in $script:personas) {
            $toml = Join-Path $script:agentsDir "$persona.toml"
            $toml | Should -Exist
        }
    }

    It 'marks every profile as agent_type "subagent" with a description and a pointer to its persona .md' {
        foreach ($persona in $script:personas) {
            $content = Get-Content -LiteralPath (Join-Path $script:agentsDir "$persona.toml") -Raw
            $content | Should -Match '(?m)^agent_type\s*=\s*"subagent"\s*$'
            $content | Should -Match '(?m)^description\s*=\s*".+"'
            $content | Should -Match ([regex]::Escape("$persona.md"))
        }
    }

    It 'keeps the report-only personas read-only (write_file/edit disabled)' {
        foreach ($persona in @('code-reviewer', 'security-auditor')) {
            $content = Get-Content -LiteralPath (Join-Path $script:agentsDir "$persona.toml") -Raw
            $content | Should -Match 'disabled_tools\s*=\s*\[[^\]]*"write_file"[^\]]*"edit"[^\]]*\]'
        }
    }

    It 'names every spawnable subagent in AGENTS.md' {
        $agentsMd = Get-Content -LiteralPath $script:agentsMdPath -Raw
        foreach ($persona in $script:personas) {
            $agentsMd | Should -Match ([regex]::Escape($persona))
        }
    }
}

Describe '.vibe/hooks.toml' {

    BeforeAll {
        $script:hooksToml = Get-Content -LiteralPath $script:hooksTomlPath -Raw
    }

    It 'exists and declares the six project hooks' {
        $script:hooksTomlPath | Should -Exist
        foreach ($name in @('session-context', 'pester-after-test-engineer', 'review-verdict-notice',
                'guard-shell', 'validate-subagent-spawn', 'guard-git-commit-push')) {
            $script:hooksToml | Should -Match "(?m)^name\s*=\s*`"$name`"\s*$"
        }
    }

    It 'references only helper scripts that exist under .vibe/hooks/' {
        $commands = [regex]::Matches($script:hooksToml, 'command\s*=\s*"pwsh -NoProfile -File ([^"]+)"')
        $commands.Count | Should -BeGreaterThan 0
        foreach ($m in $commands) {
            $scriptPath = Join-Path $script:repoRoot ($m.Groups[1].Value -replace '/', [IO.Path]::DirectorySeparatorChar)
            $scriptPath | Should -Exist
        }
    }
}

Describe 'hook script Guard-Shell-Command.ps1 (pre_tool shell guard)' {

    # Test cases must be plain Describe-body variables: Pester evaluates -TestCases at
    # discovery time, before any BeforeAll runs. The script path goes into BeforeAll,
    # because Describe-body variables are not visible in It blocks at runtime.
    BeforeAll {
        $script:guard = Join-Path $script:hooksDir 'Guard-Shell-Command.ps1'
    }

    $denyCases = @(
        @{ Command = 'git push --force origin master';           Reason = 'force push' }
        @{ Command = 'git push -f origin master';                  Reason = 'force push' }
        @{ Command = 'pwsh -Command "Invoke-Expression `$data"';  Reason = 'Invoke-Expression' }
        @{ Command = 'echo x | iex';                              Reason = 'Invoke-Expression' }
        @{ Command = 'Install-Module ImportExcel -Force';          Reason = 'never installs or updates' }
        @{ Command = 'cp foo.dll lib/itext/';                     Reason = 'lib/' }
        @{ Command = 'rm lib/x.dll';                               Reason = 'lib/' }
        @{ Command = 'rm -rf .';                                  Reason = 'recursive' }
        @{ Command = 'rm -rf / --no-preserve-root';                Reason = 'no-preserve-root' }
    )
    $allowCases = @(
        @{ Command = 'git status' }
        @{ Command = 'git push origin feature/x' }
        @{ Command = 'rm -rf out/' }
        @{ Command = 'pwsh -File FillPdf.ps1 -Data data.csv' }
        @{ Command = 'grep -ri iex functions/' }
    )

    It 'denies "<Command>" with reason "<Reason>"' -TestCases $denyCases {
        param($Command, $Reason)
        $out = Invoke-HookScript -Path $script:guard -Payload (New-ToolHookPayload -Command $Command)
        $out | Should -Match '"decision"\s*:\s*"deny"'
        # escape each word separately so spaces become \s+ instead of a double-escaped literal
        $reasonPattern = ($Reason -split '\s+' | ForEach-Object { [regex]::Escape($_) }) -join '\s+'
        $out | Should -Match $reasonPattern
    }

    It 'allows "<Command>" silently (no deny on stdout)' -TestCases $allowCases {
        param($Command)
        $out = Invoke-HookScript -Path $script:guard -Payload (New-ToolHookPayload -Command $Command)
        $out | Should -Not -Match '"deny"'
    }
}

Describe 'hook script Review-Verdict-Notice.ps1 (post_agent review verdicts)' {

    BeforeAll {
        $script:notifier = Join-Path $script:hooksDir 'Review-Verdict-Notice.ps1'
    }

    It 'surfaces a REQUEST CHANGES verdict as a system message' {
        $payload = @{ hook_event_name = 'post_agent'; agent_name = 'code-reviewer'; response_text = '**Verdict:** REQUEST CHANGES' } |
            ConvertTo-Json -Compress
        $out = Invoke-HookScript -Path $script:notifier -Payload $payload
        $out | Should -Match '"system_message"'
        $out | Should -Match 'REQUEST CHANGES'
    }

    It 'surfaces CRITICAL findings as blocking' {
        $payload = @{ hook_event_name = 'post_agent'; agent_name = 'security-auditor'; response_text = '#### [CRITICAL] path traversal' } |
            ConvertTo-Json -Compress
        $out = Invoke-HookScript -Path $script:notifier -Payload $payload
        $out | Should -Match 'CRITICAL'
    }

    It 'stays silent on an APPROVE verdict' {
        $payload = @{ hook_event_name = 'post_agent'; agent_name = 'code-reviewer'; response_text = '**Verdict:** APPROVE' } |
            ConvertTo-Json -Compress
        $out = Invoke-HookScript -Path $script:notifier -Payload $payload
        $out | Should -Not -Match 'system_message'
    }
}

Describe 'hook script Session-Context.ps1 (session_start context)' {

    It 'returns additional_context JSON containing the current branch' {
        $payload = @{ hook_event_name = 'session_start'; source = 'startup' } | ConvertTo-Json -Compress
        Push-Location $script:repoRoot
        try {
            $out = Invoke-HookScript -Path (Join-Path $script:hooksDir 'Session-Context.ps1') -Payload $payload
        } finally {
            Pop-Location
        }
        $parsed = $out | ConvertFrom-Json
        $parsed.hook_specific_output.additional_context | Should -Match 'branch:'
    }
}

Describe 'hook script Validate-Subagent-Spawn.ps1 (pre_tool on agents_spawn)' {

    BeforeAll {
        $script:spawnValidator = Join-Path $script:hooksDir 'Validate-Subagent-Spawn.ps1'
    }

    # Case arrays live in the Describe body: Pester evaluates -TestCases at discovery time.
    $denyCases = @(
        @{ ConfigName = 'random-agent'; Message = 'Review the uncommitted diff and return a categorized report.'; Reason = 'unknown subagent type' }
        @{ ConfigName = 'code-reviewer'; Message = 'do it'; Reason = 'min. 40 characters' }
    )
    $allowCases = @(
        @{ ConfigName = 'code-reviewer';  Message = 'Review the uncommitted diff and return a categorized report.' }
        @{ ConfigName = 'explore';       Message = 'Find all callers of ConvertTo-FieldMap and report the list.' }
        @{ ConfigName = '';              Message = 'Map the callers of Set-PdfFormFields across functions and ADRs, report the list.' }
    )

    It 'denies config_name "<ConfigName>" with message "<Message>" (reason: <Reason>)' -TestCases $denyCases {
        param($ConfigName, $Message, $Reason)
        $out = Invoke-HookScript -Path $script:spawnValidator -Payload (New-SpawnHookPayload -ConfigName $ConfigName -Message $Message)
        $out | Should -Match '"decision"\s*:\s*"deny"'
        $reasonPattern = ($Reason -split '\s+' | ForEach-Object { [regex]::Escape($_) }) -join '\s+'
        $out | Should -Match $reasonPattern
    }

    It 'allows config_name "<ConfigName>" with a proper task+report message' -TestCases $allowCases {
        param($ConfigName, $Message)
        $out = Invoke-HookScript -Path $script:spawnValidator -Payload (New-SpawnHookPayload -ConfigName $ConfigName -Message $Message)
        $out | Should -Not -Match '"deny"'
    }
}

Describe 'hook script Guard-Git-Commit.ps1 (pre_tool on git commit/push)' {

    BeforeAll {
        $script:gitGuard = Join-Path $script:hooksDir 'Guard-Git-Commit.ps1'
        # Hermetic temp repo: the guard inspects the real index of its cwd.
        $script:tempRepo = Join-Path ([System.IO.Path]::GetTempPath()) "vibe-git-guard-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $script:tempRepo | Out-Null
        Push-Location $script:tempRepo
        git init -q
        git config user.email test@example.com
        git config user.name test
        'x' | Out-File -FilePath (Join-Path $script:tempRepo 'src.txt')
        git add src.txt
        git commit -qm init
        Pop-Location

        function Invoke-GitGuard {
            param([string]$Command)
            Push-Location $script:tempRepo
            try {
                return Invoke-HookScript -Path $script:gitGuard -Payload (New-ToolHookPayload -Command $Command)
            } finally {
                Pop-Location
            }
        }
    }

    AfterAll {
        Remove-Item -LiteralPath $script:tempRepo -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'denies a git push targeting master' {
        $out = Invoke-GitGuard -Command 'git push origin master'
        $out | Should -Match '"decision"\s*:\s*"deny"'
        $out | Should -Match 'master'
    }

    It 'denies a git push with refspec HEAD:master' {
        $out = Invoke-GitGuard -Command 'git push origin HEAD:master'
        $out | Should -Match '"decision"\s*:\s*"deny"'
    }

    It 'allows a git push to a feature branch' {
        $out = Invoke-GitGuard -Command 'git push origin feature/x'
        $out | Should -Not -Match '"deny"'
    }

    It 'denies a git commit while out/ is staged' {
        Push-Location $script:tempRepo
        try {
            New-Item -ItemType Directory -Path (Join-Path $script:tempRepo 'out') -Force | Out-Null
            'evil' | Out-File -FilePath (Join-Path $script:tempRepo 'out' 'evil.pdf')
            git add out/evil.pdf
            $out = Invoke-GitGuard -Command 'git commit -m "add output"'
            $out | Should -Match '"decision"\s*:\s*"deny"'
            $out | Should -Match 'must not be committed'
        } finally {
            git reset -q
            Pop-Location
        }
    }

    It 'allows a git commit with a clean index' {
        $out = Invoke-GitGuard -Command 'git commit -m "x"'
        $out | Should -Not -Match '"deny"'
    }

    It 'allows unrelated commands' {
        $out = Invoke-GitGuard -Command 'git status'
        $out | Should -Not -Match '"deny"'
    }
}

Describe 'AGENTS.md knowledge map' {

    BeforeAll {
        $script:agentsMdRaw = Get-Content -LiteralPath $script:agentsMdPath -Raw
        if ($script:agentsMdRaw -match '(?ms)^## Knowledge map\b.*?(?=^## |\z)') {
            $script:knowledgeMap = $Matches[0]
        } else {
            $script:knowledgeMap = $null
        }
    }

    It 'has a "Knowledge map" section' {
        $script:knowledgeMap | Should -Not -BeNullOrEmpty
    }

    It 'names the curated graph, the analyses dir and the gitignored graphify-out/' {
        $script:knowledgeMap | Should -Match 'docs/graphs/'
        $script:knowledgeMap | Should -Match 'docs/analyses/'
        $script:knowledgeMap | Should -Match 'graphify-out/'
    }

    It 'names only paths that exist or are gitignored ephemeral paths' {
        $tokens = Get-PathTokens -Content $script:knowledgeMap
        $tokens | Should -Not -BeNullOrEmpty
        $missing = Get-MissingPathTokens -Content $script:knowledgeMap
        $missing | Should -BeNullOrEmpty
    }

    It 'names the ai-workflow load-order reference in the .vibe/references list and the file exists' {
        $script:agentsMdRaw | Should -Match 'ai-workflow\.md'
        (Join-Path $script:vibeDir 'references' 'ai-workflow.md') | Should -Exist
    }

    It 'names the session-handoff template in the .vibe/references list and the file exists' {
        $script:agentsMdRaw | Should -Match 'session-handoff-template\.md'
        (Join-Path $script:vibeDir 'references' 'session-handoff-template.md') | Should -Exist
    }

    It 'every .vibe/references file named in the AGENTS.md references list exists' {
        if ($script:agentsMdRaw -match '(?ms)-\s+\*\*`\.vibe/references/`.*?(?=^- \*\*|\z)') {
            $section = $Matches[0]
        } else {
            $section = $null
        }
        $section | Should -Not -BeNullOrEmpty
        $names = [regex]::Matches($section, '(?m)^\s*-\s+`([^`]+)`') |
            ForEach-Object { $_.Groups[1].Value }
        $names | Should -Not -BeNullOrEmpty
        foreach ($n in $names) {
            (Join-Path $script:vibeDir 'references' $n) | Should -Exist
        }
    }
}

Describe 'persona "Load first" preambles' {

    BeforeAll {
        $script:personas = Get-ChildItem -LiteralPath $script:agentsDir -Filter '*.md' |
            ForEach-Object { $_.BaseName }
    }

    It 'every persona .md has a "Load first" section' {
        $script:personas | Should -Not -BeNullOrEmpty
        foreach ($persona in $script:personas) {
            $content = Get-Content -LiteralPath (Join-Path $script:agentsDir "$persona.md") -Raw
            $content | Should -Match '(?m)^## Load first\b'
        }
    }

    It 'every path named in a "Load first" section exists (or is gitignored)' {
        foreach ($persona in $script:personas) {
            $content = Get-Content -LiteralPath (Join-Path $script:agentsDir "$persona.md") -Raw
            if ($content -match '(?ms)^## Load first\b.*?(?=^## |\z)') {
                $missing = Get-MissingPathTokens -Content $Matches[0]
                $missing | Should -BeNullOrEmpty
            } else {
                $false | Should -BeTrue -Because "persona $persona.md has no Load first section"
            }
        }
    }
}
