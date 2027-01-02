# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

#Requires -Version 7.0

<#
.SYNOPSIS
    Verifies that the curated graph's sources.sha256 still matches the working tree.

.DESCRIPTION
    Manual pre-commit drift check for the curated graph in
    docs/graphs/fillpdf-pipeline/ (ADR 0010, spec E3). Reads sources.sha256
    (sha256sum format, entries like '<hash>  *<repo-relative path>') and:

      1. re-hashes every listed file and compares it with the recorded hash
         (line-ending-independent: CRLF/CR are normalized to LF before hashing,
         so checkouts with different core.autocrlf settings compare equal);
      2. checks coverage: every functions/*.ps1, FillPdf.ps1 and docs/adr/*.md
         must be listed (a new source file without a hash entry is drift, too).

    On any mismatch or coverage gap, prints a clean error listing the stale or
    unlisted files (never file contents) to stderr and exits 1. The same checks
    run in the Pester suite as test/GraphDrift.Tests.ps1; this script is the
    manual variant. After changing a hashed source: re-run
    build_pipeline_graph.py — it rebuilds the graph and rewrites sources.sha256
    with line-ending-normalized hashes (see docs/graphs/fillpdf-pipeline/README.md).

.PARAMETER RepoRoot
    Repository root. Defaults to the parent of this script's directory.

.PARAMETER Manifest
    Path to the sources.sha256 manifest. Defaults to
    <RepoRoot>/docs/graphs/fillpdf-pipeline/sources.sha256.

.EXAMPLE
    pwsh -NoProfile -File tools/Check-GraphDrift.ps1

.EXAMPLE
    pwsh -NoProfile -File tools/Check-GraphDrift.ps1 -RepoRoot /path/to/FillPDF
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,
    [string]$Manifest = ''
)

$ErrorActionPreference = 'Stop'

if (-not $Manifest) {
    $Manifest = Join-Path $RepoRoot 'docs/graphs/fillpdf-pipeline/sources.sha256'
}

function Get-FileSha256 {
    param([string]$Path)
    # Line-ending-independent hash: CRLF and lone CR are normalized to LF at the byte
    # level before hashing, so the manifest matches on every checkout regardless of
    # core.autocrlf or the editor's eol setting. Must stay in sync with the
    # normalization in test/GraphDrift.Tests.ps1 and build_pipeline_graph.py.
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

$problems = @()

if (-not (Test-Path -LiteralPath $Manifest -PathType Leaf)) {
    [Console]::Error.WriteLine("Error: drift manifest not found: $Manifest")
    exit 1
}

$listed = @{}
foreach ($line in (Get-Content -LiteralPath $Manifest)) {
    if ($line -notmatch '^([0-9a-fA-F]{64})\s+[* ]?(.+)$') { continue }
    $hash = $Matches[1].ToLowerInvariant()
    $rel = $Matches[2].Trim()
    $listed[$rel] = $hash
    $abs = Join-Path $RepoRoot ($rel -replace '/', [IO.Path]::DirectorySeparatorChar)
    if (-not (Test-Path -LiteralPath $abs -PathType Leaf)) {
        $problems += "missing file listed in sources.sha256: $rel"
        continue
    }
    if ((Get-FileSha256 -Path $abs) -ne $hash) {
        $problems += "stale hash (source changed, graph/manifest not refreshed): $rel"
    }
}

# Coverage: every hashed-source pattern must be listed in the manifest.
$expected = @('FillPdf.ps1')
$expected += Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'functions') -Filter '*.ps1' |
    ForEach-Object { "functions/$($_.Name)" }
$expected += Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'docs' 'adr') -Filter '*.md' |
    ForEach-Object { "docs/adr/$($_.Name)" }
foreach ($rel in $expected) {
    if (-not $listed.ContainsKey($rel)) {
        $problems += "not covered by sources.sha256 (add it, then rebuild the graph): $rel"
    }
}

if ($problems.Count -gt 0) {
    [Console]::Error.WriteLine("Error: graph drift detected in docs/graphs/fillpdf-pipeline ($($problems.Count) problem(s)):")
    foreach ($p in ($problems | Sort-Object -Unique)) {
        [Console]::Error.WriteLine("  - $p")
    }
    [Console]::Error.WriteLine("Fix: re-run build_pipeline_graph.py and refresh sources.sha256 (see docs/graphs/fillpdf-pipeline/README.md).")
    exit 1
}

Write-Host "graph drift check OK: $($listed.Count) hashed sources match the working tree"
exit 0
