# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

# Purpose of this file — it guards the curated graph in docs/graphs/fillpdf-pipeline/
# against drift (ADR 0010, spec E3):
#
#   1. every entry in sources.sha256 must match the working-tree hash of the file
#      (a code change that invalidates the graph fails the suite until the graph is
#      rebuilt and the manifest refreshed); hashes are line-ending-independent
#      (CRLF/CR normalized to LF at the byte level), so the check is stable across
#      platforms and core.autocrlf settings;
#   2. coverage: every functions/*.ps1, FillPdf.ps1 and docs/adr/*.md must be listed
#      in sources.sha256;
#   3. every node in graph.json must carry a source_file that exists, and the
#      decision layer (file_type "decision" + a "Decisions & analyses" community
#      label) must be present.
#
# The manual pre-commit variant of checks 1-2 is tools/Check-GraphDrift.ps1.
#
# Run like every suite in this repo: pin Pester and use a fresh pwsh process —
#   pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test/GraphDrift.Tests.ps1 -Output Detailed"
#
# The docs/graphs/ directory is optional: not every export of the repo carries the
# curated graph. When it is absent, this file registers zero tests at discovery
# time instead of failing (same pattern as Vibe-Config.Tests.ps1 for .vibe/).

$script:graphDirProbe = Join-Path $PSScriptRoot '..' 'docs' 'graphs' 'fillpdf-pipeline'
if (-not (Test-Path -LiteralPath $graphDirProbe)) {
    return
}

BeforeAll {

    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:graphDir = Join-Path $script:repoRoot 'docs' 'graphs' 'fillpdf-pipeline'
    $script:manifestPath = Join-Path $script:graphDir 'sources.sha256'
    $script:graphJsonPath = Join-Path $script:graphDir 'graph.json'

    function Get-FileSha256 {
        param([string]$Path)
        # Line-ending-independent hash: CRLF and lone CR are normalized to LF at the
        # byte level before hashing, so sources.sha256 matches on every checkout
        # regardless of core.autocrlf or the editor's eol setting (regression guard
        # for the CI drift failures caused by raw-byte hashing).
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $normalized = [System.Collections.Generic.List[byte]]::new($bytes.Length)
        for ($i = 0; $i -lt $bytes.Length; $i++) {
            if ($bytes[$i] -eq 0x0D) {
                if ($i + 1 -lt $bytes.Length -and $bytes[$i + 1] -eq 0x0A) { $i++ }
                $normalized.Add(0x0A)
            }
            else {
                $normalized.Add($bytes[$i])
            }
        }
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            return ([BitConverter]::ToString($sha.ComputeHash($normalized.ToArray()))).Replace('-', '').ToLowerInvariant()
        } finally {
            $sha.Dispose()
        }
    }

    # Parse a sha256sum manifest ('<hash>  *<repo-relative path>') into rel -> hash.
    function Get-ManifestEntries {
        param([string]$Path)
        $entries = @{}
        foreach ($line in (Get-Content -LiteralPath $Path)) {
            if ($line -match '^([0-9a-fA-F]{64})\s+[* ]?(.+)$') {
                $entries[$Matches[2].Trim()] = $Matches[1].ToLowerInvariant()
            }
        }
        return $entries
    }

    function Resolve-RepoRelative {
        param([string]$Rel)
        return Join-Path $script:repoRoot ($Rel -replace '/', [IO.Path]::DirectorySeparatorChar)
    }
}

Describe 'curated graph drift — sources.sha256 vs working tree' {

    BeforeAll {
        $script:entries = Get-ManifestEntries -Path $script:manifestPath
    }

    It 'manifest exists and lists sources' {
        $script:manifestPath | Should -Exist
        $script:entries.Count | Should -BeGreaterThan 0
    }

    It 'every listed source hash matches the working tree' {
        $stale = @()
        foreach ($rel in $script:entries.Keys) {
            $abs = Resolve-RepoRelative -Rel $rel
            if (-not (Test-Path -LiteralPath $abs -PathType Leaf)) {
                $stale += "missing: $rel"
            } elseif ((Get-FileSha256 -Path $abs) -ne $script:entries[$rel]) {
                $stale += "stale hash: $rel"
            }
        }
        $stale | Should -BeNullOrEmpty
    }

    It 'hashing is line-ending independent: CRLF and LF of the same content hash equally' {
        # Regression guard: sources.sha256 must match on every checkout
        # (core.autocrlf / editor eol must not cause drift).
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-drift-eol-" + [guid]::NewGuid().ToString('N') + '.txt')
        try {
            [System.IO.File]::WriteAllText($tmp, "line1`r`nline2`r`n", [System.Text.UTF8Encoding]::new($false))
            $crlfHash = Get-FileSha256 -Path $tmp
            [System.IO.File]::WriteAllText($tmp, "line1`nline2`n", [System.Text.UTF8Encoding]::new($false))
            $lfHash = Get-FileSha256 -Path $tmp
            $crlfHash | Should -Be $lfHash
        } finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }

    It 'covers all functions/*.ps1, FillPdf.ps1 and docs/adr/*.md' {
        $expected = @('FillPdf.ps1')
        $expected += Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'functions') -Filter '*.ps1' |
            ForEach-Object { "functions/$($_.Name)" }
        $expected += Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'docs' 'adr') -Filter '*.md' |
            ForEach-Object { "docs/adr/$($_.Name)" }
        $uncovered = @($expected | Where-Object { -not $script:entries.ContainsKey($_) })
        $uncovered | Should -BeNullOrEmpty
    }
}

Describe 'curated graph — graph.json grounded in real files' {

    BeforeAll {
        $script:graph = Get-Content -LiteralPath $script:graphJsonPath -Raw | ConvertFrom-Json
    }

    It 'graph.json exists and has nodes and links' {
        $script:graphJsonPath | Should -Exist
        @($script:graph.nodes).Count | Should -BeGreaterThan 0
        @($script:graph.links).Count | Should -BeGreaterThan 0
    }

    It 'every node source_file exists in the working tree' {
        $missing = @()
        foreach ($node in $script:graph.nodes) {
            $sf = [string]$node.source_file
            if ([string]::IsNullOrWhiteSpace($sf)) { $missing += "node $($node.id) has no source_file"; continue }
            if (-not [IO.Path]::IsPathRooted($sf)) { $sf = Resolve-RepoRelative -Rel $sf }
            # file or directory — e.g. the lib/ node points at the vendored-packages dir
            if (-not (Test-Path -LiteralPath $sf)) { $missing += "$($node.id): $($node.source_file)" }
        }
        $missing | Should -BeNullOrEmpty
    }

    It 'carries the decision layer: decision nodes and a "Decisions & analyses" community label' {
        $decisionNodes = @($script:graph.nodes | Where-Object { $_.file_type -eq 'decision' })
        $decisionNodes.Count | Should -BeGreaterThan 0
        $labels = @($script:graph.nodes | ForEach-Object { $_.community_name } | Select-Object -Unique)
        ($labels | Where-Object { $_ -match 'Decisions & analyses' }) | Should -Not -BeNullOrEmpty
    }
}
