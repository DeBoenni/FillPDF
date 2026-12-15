# Testing Patterns Reference (PowerShell / Pester)

Quick reference of PowerShell testing patterns for this repo, illustrating the universal
principles from the `test-driven-development` skill (Arrange-Act-Assert, naming, mock
discipline, anti-patterns). The syntax below is PowerShell/Pester-specific; the principles
transfer to any ecosystem.

## How This Repo Tests Today

- **Smoke / harness test:** `test/test_FillPDF.ps1` — a plain pwsh script (not a framework) that
  runs the `FillPdf.ps1` entry point as a child process against
  `test/pdf-templates/test.pdf`, `test/test-data/data.csv` and `test/test-mapping/mapping.json`,
  in a temp dir, with default flattening and with `-NoFlatten`. Run:

  ```powershell
  pwsh -File test/test_FillPDF.ps1
  ```

  It asserts on its own: exit codes (0 on success, 1 on the error paths), one written PDF per
  data row, the `<template>_filled_<row>.pdf` naming, and the field values read back from each
  output PDF.

- **Fixtures:** inputs live under `test/pdf-templates/`, `test/test-data/` and
  `test/test-mapping/`. Tests resolve them from `$PSScriptRoot` — e.g.
  `Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'` — never by walking up to the repo root.
  `test_Notenzeugnis.pdf` with `test_Notenzeugnis.xlsx` and `mapping_Notenzeugnis.json` is the
  XLSX example; `test1.pdf` with `data1.csv` and `mapping1.json` is for manual runs.

- **Unit tests (Pester 5.x only):** add `*.Tests.ps1` files under `test/` and run:

  This repository currently targets Pester 5. Pester 6 is not supported because the test suite uses the Pester 5 assertion syntax (Should -Be, Should -Throw, etc.).
  The verified/recommended version is Pester 5.7.1.
  A bare `Invoke-Pester` loads the newest installed Pester (6.x if present), so pin the version first with
  `Import-Module Pester -RequiredVersion 5.7.1`. Run each suite pass in a fresh pwsh process. On the supported
  runtimes (pwsh 7.6 LTS / .NET 10 and pwsh 7.7.1+ / .NET 11.0.1+, ADR 0012) repeated in-process passes are
  verified safe (2026-12-15 experiment: 3 consecutive passes in one pwsh 7.7.1 process); .NET 11.0.0
  (pwsh 7.7.0) is rejected at startup — there a long-lived session could fail process-wide with iText `SetValue`
  NREs (ADR 0006, see docs/testing.md and docs/analyses/ERROR_setvalue-nre/).

  ```powershell
  Install-Module Pester -Scope CurrentUser -Force -RequiredVersion 5.7.1    # once, requires pwsh 7
  Invoke-Pester -Path ./test -Output Detailed                               # full suite
  Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1'         # suite without the .vibe config tests
  Invoke-Pester -Path ./test/Set-PdfFormFields.Tests.ps1                    # single file
  Invoke-Pester -Path ./test -TestName 'loads assemblies'                   # single It block
  ```

  Every test file starts with `#Requires -Version 7.0`.

  `Vibe-Config.Tests.ps1` guards the `.vibe/` config itself (agent TOMLs, hooks.toml, hook
  scripts). The `.vibe/` directory is optional: when it is absent, that file discovers zero
  tests instead of failing, so the suite stays green without the AI setup (see `docs/testing.md`).

  `Read-ExcelData.Tests.ps1` additionally needs the `ImportExcel` module, because it creates its
  workbooks with `Export-Excel` from that module; without it those tests fail
  rather than skip. The same applies to any future XLSX test.

## Test Structure (Arrange-Act-Assert in Pester)

```powershell
#Requires -Version 7.0

# One top-level BeforeAll per file: dot-source the code under test here so every
# Describe block in the file sees it (a BeforeAll inside a Describe is visible
# only within that Describe).
BeforeAll {
    # Arrange once per file: load the code under test, iText and the fixture path
    . (Join-Path $PSScriptRoot '..' 'functions' 'Import-iText.ps1')
    Import-iText | Out-Null
    $script:template = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
}

Describe 'Set-PdfFormFields' {


    BeforeEach {
        # Arrange per test: fresh temp output dir
        $script:outDir = Join-Path ([System.IO.Path]::GetTempPath()) "fillpdf-test-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $script:outDir | Out-Null
    }
    AfterEach {
        Remove-Item -LiteralPath $script:outDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'fills a text field and the value can be read back from the output PDF' {
        # Act — -FlattenFields:$false keeps the field readable in the output
        $out = Join-Path $script:outDir 'filled.pdf'
        Set-PdfFormFields -Path $script:template -Data @{ 'Textfeld 1' = 'Hallo' } `
            -OutputPath $out -FlattenFields:$false

        # Assert
        $out | Should -Exist
        (Get-PdfFieldNames -Path $out) | Should -Contain 'Textfeld 1'
        # Get-PdfFieldValue is the read-back helper defined in test/test_FillPDF.ps1
        Get-PdfFieldValue -Path $out -Field 'Textfeld 1' | Should -Be 'Hallo'
    }

    It 'throws when a mapped field does not exist in the PDF' {
        $out = Join-Path $script:outDir 'bad.pdf'
        { Set-PdfFormFields -Path $script:template -Data @{ 'NoSuchField' = 'x' } -OutputPath $out } |
            Should -Throw -ExpectedMessage '*not found in PDF*'
    }
}
```

`BeforeAll` placement rules (Pester 5 is the supported target):

- One `BeforeAll` at file top level (outside all `Describe` blocks) applies to the whole file — use it for
  shared dot-sourcing, so every `Describe` in the file sees the functions.
- A `BeforeAll` inside a `Describe` is visible only within that block; sibling `Describe` blocks do not
  see it.
- Never put two `BeforeAll` blocks in one `Describe`: Pester 5 runs only the last one (Pester 6 runs all of
  them — which is why tests written against Pester 6 semantics fail under Pester 5). Merge multiple setup
  steps into a single block.

## Test Naming Conventions

```powershell
# Pattern: It '<expected behavior in plain English>'
Describe 'Import-iText' {
    It 'loads all itext assemblies from lib/ on first call' { }
    It 'returns an empty list when called a second time (idempotent)' { }
    It 'throws when the lib folder does not exist' { }
}

Describe 'ConvertTo-FieldMap' {
    It 'maps PDF field names to data columns' { }
    It 'throws when a mapped column is missing from the data row' { }
    It 'converts a null data value to an empty string' { }
}
```

## Common Assertions (Pester 5 `Should`)

```powershell
$result | Should -Be 42                 # strict equality
$result | Should -BeExactly 'abc'       # case-sensitive
$obj    | Should -BeLike '*pattern*'    # wildcard
$col    | Should -Contain 'Textfeld 1'  # collection contains
$col    | Should -HaveCount 4           # (Pester 5.5+: -HaveCount; older: $col.Count | Should -Be 4)
$path   | Should -Exist                 # file exists
$null   | Should -BeNullOrEmpty
{ $fn() } | Should -Throw               # error paths
{ $fn() } | Should -Throw -ExpectedMessage '*not found*'
{ $fn() } | Should -Not -Throw
```

## Mocking / Test Doubles

```
Mock (replace) only at boundaries:     Don't mock:
├── File system (use temp dirs)        ├── Internal helper functions
├── The PDF input (synthetic test.pdf) ├── Pure data transforms (ConvertTo-FieldMap)
└── Time (fixed timestamps)            └── iText itself — real DLLs from lib/, always
```

Prefer real implementations over fakes: run against the real
`test/pdf-templates/test.pdf` and the real iText assemblies from `lib/`. Only isolate the file
system (temp output dirs) so tests are repeatable and never touch `out/`.

## What to Cover for FillPDF

| Area | Example tests |
|---|---|
| `Import-iText` | loads assemblies once; idempotent second call; throws on missing `lib/`; picks the best TFM folder per runtime |
| Data import (CSV) | decodes the requested encoding (windows-1252 covered); skips blank lines; header-only file throws |
| Data import (XLSX) | reads the first worksheet only; throws when the workbook has no rows; throws with a clean message when `ImportExcel` is missing |
| Format dispatch | `.csv` and `.xlsx` select their reader by extension; `.xls`/`.xlsm`/unknown extensions are rejected before any parsing |
| Field mapping | data column → PDF field mapping; missing column throws; null → empty string |
| Filling | text field value read back from output PDF; checkbox `/Yes` → `Yes` for `/Btn` fields; `-FlattenFields` (the default) removes the AcroForm |
| Errors | missing input PDF → exit 1 + stderr message; PDF without AcroForm → clean error; malformed CSV → clean error |
| Output safety | output path is always under the output directory; input PDF is never modified |

## Test Anti-Patterns

| Anti-Pattern | Problem | Better approach |
|---|---|---|
| Testing implementation details | Breaks on refactor | Assert on outputs (PDF field values, files written, exit codes) |
| Shared mutable state between tests | Tests pollute each other | Fresh temp dir per test (`BeforeEach`/`AfterEach`) |
| Testing iText itself | Wastes time, not your bug | Use the real lib, assert only on what your code controls |
| Skipping tests to get green | Hides real bugs | Fix or delete the test |
| `-ExactlyOnce`-style interaction mocks everywhere | Tests pass, behavior breaks | State-based assertions |
| Overly broad assertions (`Should -Not -BeNullOrEmpty` on everything) | Doesn't catch regressions | Assert the specific expected value |
| No error-path tests | Swallowed errors, false confidence | Every `throw` in the code has a `Should -Throw` test |
| Manual-only verification | Doesn't persist | Anything verified by hand once goes into a Pester test |


## Test Evidence

Never claim that tests pass unless the command was actually executed.

For every recorded Pester verification, capture at least:

- PowerShell version
- loaded Pester version
- exact command executed
- Passed / Failed / Skipped counts
- whether the command completed successfully

Example:

Verification (2026-12-01):
- PowerShell: 7.x.x
- Pester: 5.x.x
- Command: `Invoke-Pester -Path ./test -Output Detailed`
- Result: 52 passed / 0 failed / 0 skipped

Do not infer test results from code inspection or from previous runs.
Do not copy test counts from an earlier implementation plan.
If the test suite cannot be executed, record that explicitly instead of
reporting it as green.