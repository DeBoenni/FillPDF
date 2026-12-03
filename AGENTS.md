# FillPDF — Agent Instructions

This file is auto-loaded by Vibe (and other agent harnesses) at the start of every session in
this project. Keep it current: when the stack, layout, or conventions change, update it.

## What This Project Is

FillPDF is a **PowerShell 7 tool that fills PDF AcroForm fields** using iText 9.8.1.1, which
is vendored unpacked into `lib/` (53 NuGet packages, committed). Data comes from
semicolon-delimited CSV or from an Excel workbook (`.xlsx`, first worksheet only); XLSX input
needs the PowerShell module `ImportExcel`. There is no `.csproj`, no NuGet restore, and no
network access at runtime.

- Run the main script: `pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data
  test/test-data/data.csv -Mapping test/test-mapping/mapping.json -OutputDir out` — writes one
  filled PDF per data row. Swap in `test/pdf-templates/test_Notenzeugnis.pdf`,
  `test/test-data/test_Notenzeugnis.xlsx` and `test/test-mapping/mapping_Notenzeugnis.json`
  for the XLSX path (needs `ImportExcel`).
- Extended mapping (ADR 0007): `-Mapping`/`-Data` also take a raw JSON string or an object,
  and there is a new `-Variables` for per-run values, e.g.
  `pwsh -File FillPdf.ps1 -Template t.pdf -Data $rows -Mapping @{ 'Schulname' = @{ variable = 'SchoolName' }; 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' } } -Variables @{ SchoolName = 'Grundschule' } -OutputDir out`.
- Run the main script's smoke test: `pwsh -File test/test_FillPDF.ps1` — runs `FillPdf.ps1`
  in a temp dir and asserts exit codes, written PDFs and the field values read back.
- Run unit tests (Pester 5.7.1; Pester 6 is not supported): pin the version and run the suite in a
  fresh process — `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"` — see
  `.vibe/references/testing-patterns.md`.
- PowerShell 7+ is required everywhere (`#Requires -Version 7.0`).

## Layout

```
FillPdf.ps1                  # entry point: dot-sources functions/*.ps1, calls Import-iText,
                             # then writes one filled PDF per data row
functions/
  Import-iText.ps1           # loads all itext*.dll from lib/ (best TFM per runtime), idempotent,
                             # plus an AppDomain.AssemblyResolve fallback for transitive deps
  Import-SemicolonCsv.ps1    # reads a semicolon-delimited CSV into row objects (encoding-aware)
  Read-ExcelData.ps1         # reads the first worksheet of an .xlsx via ImportExcel\Import-Excel
  Get-PdfFieldNames.ps1      # returns the sorted AcroForm field names of a PDF
  ConvertTo-DateString.ps1   # value -> string; DateTime/DateTimeOffset with invariant-culture format, rest [string]
  Resolve-JsonInput.ps1      # shared detection for -Mapping/-Data/-Variables: file path | raw JSON string | object
  Resolve-Mapping.ps1        # normalizes+validates the mapping (path | JSON | object) into field -> spec (ADR 0007)
  ConvertTo-JsonArgument.ps1 # serializes object parameters for the isolated child (inline JSON, temp file + env var above the limit)
  ConvertTo-FieldMap.ps1     # maps a data row to PDF field name -> value via a field/column map or extended spec (column/variable/env/value/concat + dateFormat/separator/map), gains -Variables
  Set-PdfFormFields.ps1      # fills AcroForm fields of a PDF and writes the result to a new file
  Update-ChoiceFieldAppearances.ps1 # repairs negative first-Td baselines in /Ch appearance
                             # streams after SetValue (metric-centered; see ADR 0005)
lib/
  <PackageId>.<Version>/     # vendored NuGet packages, minimized to the TFM assets pwsh 7 can
                             # load (netstandard*, or best net4x as fallback); the .nupkg inside
                             # each folder keeps the full original package. Transitive closure of
                             # itext 9.8.1.1. BouncyCastle deliberately absent — see docs/adr/0001
test/
  test_FillPDF.ps1           # smoke-test harness for FillPdf.ps1: asserts exit codes, outputs,
                             # and field values read back from the filled PDFs
  pdf-templates/
    test.pdf                 # AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)
    test1.pdf                # second template (fields: Textfeld_ComicSans, Textfeld_ComicSansCRLF)
    test_Notenzeugnis.pdf    # larger report-card template used for the XLSX example
    test_CombinationFields.pdf # height-sweep fixture: nine /Ch comboboxes, 4.5–15.9 pt tall,
                             # used by the ADR 0005 baseline tests
  test-data/
    data.csv                 # semicolon-delimited test data — synthetic, never real PII
    data1.csv                # test data for test1.pdf — synthetic, never real PII
    test_Notenzeugnis.xlsx   # XLSX test data for test_Notenzeugnis.pdf — synthetic
    test_CombinationFields.csv # one synthetic row for test_CombinationFields.pdf
  test-mapping/
    mapping.json             # field mapping for test.pdf + data.csv (PDF field -> data column)
    mapping1.json            # field mapping for test1.pdf + data1.csv
    mapping_Notenzeugnis.json # field mapping for test_Notenzeugnis.pdf + test_Notenzeugnis.xlsx
    mapping_CombinationFields.json # field mapping for test_CombinationFields.pdf + test_CombinationFields.csv
  *.Tests.ps1                # Pester unit tests (add these; see testing-patterns.md)
gui/
  FillPdfGui.ps1             # GUI proof of concept (ADR 0008, extension ADR 0009): WPF thin shell,
                             # start with `pwsh -STA -File gui/FillPdfGui.ps1` on Windows; never loads
                             # iText in its own process — all PDF work runs in child pwsh processes (ADR 0004)
  FillPdfGui.xaml            # WPF layout, default (ADR 0010, layout v3: mapping in the right column,
                             # flow 1 Vorlage / 2 Daten / 3 Tabelle / 4 Mapping / 5-6 Output+Run):
                             # menu bar (theme/About), drop zones, editable DataGrids (data table +
                             # mapping grid), mapping JSON box, log, output list; colors are window
                             # resource keys (DynamicResource) for Hell/Dunkel themes; further layouts
                             # can be added as gui/*.xaml via -Layout — every gui/*.xaml must expose the
                             # same x:Name control set (enforced by test/FillPdfGui.Tests.ps1)
  dialogs/                   # small dialog XAML parsed at runtime: NewTableDialog, InputDialog, AboutDialog
  functions/
    ConvertFrom-ClipboardTable.ps1 # TSV clipboard text -> columns + row objects (unit-tested in test/)
    ConvertFrom-ColumnList.ps1     # column names one per line -> unique column list (unit-tested)
    ConvertTo-TableRows.ps1        # re-key row objects to a new column set, optional -Rename (unit-tested)
    ConvertFrom-MappingJson.ps1    # mapping JSON -> simple grid entries + preserved extended specs
    ConvertTo-MappingJson.ps1      # grid entries + extended specs -> mapping JSON (both unit-tested)
docs/adr/
  0001-....md                # architecture decision records, numbered; 0003 records the XLSX import,
                             # 0004 the per-run process isolation, 0005 the choice-field baseline repair
docs/plans/
  <slug>/plan.md             # implementation plans; a single file is plan and task tracker at once
                             # (checkboxes are the only progress record)
docs/BACKLOG.md              # feature ideas and enhancements under consideration
.vibe/                       # the AI assistant system for this project — see below
out/                         # generated PDFs (gitignored)
```

## Conventions

- **Functions** live in `functions/*.ps1`, one per file, with full comment-based help
  (`.SYNOPSIS` / `.DESCRIPTION` / `.PARAMETER` / `.OUTPUTS`) like `Import-iText.ps1`.
  Approved PowerShell verbs; `[CmdletBinding()]` on advanced functions.
- **Scripts** set `$ErrorActionPreference = 'Stop'`; user-facing errors go to
  `[Console]::Error.WriteLine("Error: ...")` with `exit 1`.
- **Paths**: use `-LiteralPath` for anything user-supplied; `Resolve-Path` before acting on a
  path; never overwrite the input PDF — outputs go to the output directory only.
- **CSV** is semicolon-delimited; encoding is explicit (register
  `CodePagesEncodingProvider` before `GetEncoding`, cf. `Import-SemicolonCsv`).
- **XLSX** input is read by `Read-ExcelData` through `ImportExcel\Import-Excel`, first worksheet
  only, `.xlsx` only. `FillPdf.ps1` picks the reader from the resolved `-Data` extension and
  rejects anything else — no content sniffing, no fallback between readers. CSV runs must keep
  working without `ImportExcel` installed.
- **`-EncodingName` applies to CSV only.** It is ignored for XLSX and must stay that way.
- **Checkbox/radio** values in data files use PDF name notation (`/Yes`, `/Off`); the leading
  slash is stripped for `/Btn` fields when setting the value.
- **iText types** may only be used after `Import-iText` has run; keep `Import-iText`
  idempotent (safe to call multiple times).
- **Field names** must be validated against the PDF's actual fields — unknown names throw.
- **Extended mapping (ADR 0007)**: `-Mapping`, `-Data` and `-Variables` each accept a file path,
  a raw JSON string or an object (detection in that order; a string that is neither an existing
  path nor parseable JSON is a clean error). Mapping values are a plain string (column
  shorthand) or an object with exactly one source key (`column`/`variable`/`env`/`value`/`concat`)
  plus optional `dateFormat`/`separator`/`map`; `dateFormat`+`map` together throw. The mapping is
  declarative only — never evaluate it (no `"code"` property, no `Invoke-Expression`).
- **Process isolation with objects (ADR 0004 + 0007)**: the relaunch forwards object parameters
  as inline JSON; payloads above the inline limit go to a temp file + `FILLPDF_JSON_<PARAMETER>`
  env var (child reads and deletes it, parent cleans up). `FILLPDF_ISOLATED=1` callers may pass
  live objects directly. `-EncodingName` applies to CSV paths only.
- **Choice-field baselines**: after `SetValue`, `Set-PdfFormFields` calls
  `Update-ChoiceFieldAppearances`, which rewrites negative first-`Td` baselines in `/Ch`
  appearance streams to the metric-centered position (guarded by `y < 0` and
  corrected-`y` > current-`y`, so it is idempotent and self-disabling) — see ADR 0005.
- **GUI (PoC, ADR 0008 + ADR 0009)**: `gui/FillPdfGui.ps1` is a thin WPF shell around the CLI — it
  never loads iText in its own long-lived process (ADR 0004); field-name reads, data-file reads and
  the fill run all go to child pwsh processes, and the core (`FillPdf.ps1`/`functions/`) stays
  unchanged. Features: drag & drop/dialogs for template/data/mapping, manual table creation
  ("Neue Tabelle …" + column toolbar), TSV paste, structured mapping grid with JSON raw view and
  explicit sync buttons, menu bar with Hell/Dunkel themes (not persisted) and About dialog.
  Start on Windows with `pwsh -STA -File gui/FillPdfGui.ps1`. Design:
  `docs/adr/0008-gui-design-and-wpf-poc.md`, `docs/adr/0009-gui-extension-manual-table-mapping-editor-themes.md`,
  plan: `docs/plans/gui-poc/plan.md`. Pure GUI helpers live in `gui/functions/` and are unit-tested
  in `test/` (incl. the WPF-free static wiring check `test/FillPdfGui.Tests.ps1`); the window itself
  is verified manually on Windows per the plan.
- **Process isolation**: `FillPdf.ps1` relaunches itself once in a child pwsh per run
  (ADR 0004) so a .NET 11 JIT miscompilation inside iText cannot poison later runs
  (analysis: `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`). Recursion
  guard: `FILLPDF_ISOLATED=1`. Consequence for tests and tooling: `FillPdf.ps1` always
  exits with the isolated run's exit code, and no in-process state carries between
  invocations.

## Dependencies (`lib/`)

- To add/update a package: download the `.nupkg` from
  `https://api.nuget.org/v3-flatcontainer/<id>/<version>/<id>.<version>.nupkg`, verify it
  against the `.nupkg.sha512`, unpack to `lib/<PackageId>.<Version>/`, then minimize: keep
  only the `netstandard*` folders under the package's `lib/` (or the single highest `net4x`
  folder if it has no netstandard), and drop `ref/`, `runtimes/`, `build*/`, `analyzers/`,
  `*.png`. Commit and record the change in a new ADR under `docs/adr/`. Full rationale:
  `docs/adr/0001-lib-nuget-vendoring-and-import.md`.
- iText core is **AGPL v3** — keep the license files in `lib/`; distribution must comply.
- Do not patch DLLs in place; replace whole packages.

## Dependencies (`ImportExcel`)

- `ImportExcel` is an **external PowerShell module**, not vendored: it is needed only for
  `-Data *.xlsx` and is resolved from the machine's module path at runtime.
- `Read-ExcelData` checks for it with `Get-Module -ListAvailable` and throws
  `required PowerShell module 'ImportExcel' not found`. Never add an auto-install, an update
  check, or a network call — installation stays with the user (see
  `docs/adr/0003-add-xlsx-import-with-importexcel.md`).
- Keep the check inside `Read-ExcelData` so CSV-only runs never load the module.
- The XLSX unit tests use `Export-Excel` from the same module to build their workbooks, so they
  only pass where it is installed.

## Security

Input PDFs, data files (CSV and XLSX), mappings, and paths are **untrusted**. Follow
`.vibe/references/security-checklist.md` (threat model, input validation, output-path
containment, secrets/PII, vendored-dependency supply chain, malicious-PDF handling). Hard
rules: no secrets or real PII in code/logs/commits; no `Invoke-Expression` on data; clean
error messages without stack traces or row data; inputs are not size-capped — see
`docs/adr/0002-input-size-cap-deferred.md`.

## Git

- Default branch: `master`. Short imperative commit subjects (see history). Commits made
  through Vibe include the `Generated by Mistral Vibe` / `Co-Authored-By` trailer.
- Never commit `out/`, real filled PDFs, or real data files (`.gitignore` covers `out/`,
  `*.nupkg`, logs, IDE state).
- Record design decisions as ADRs in `docs/adr/` (use `documentation-and-adrs`).

## Testing

- Smoke harness: `pwsh -File test/test_FillPDF.ps1` (runs the entry point in a temp dir;
  asserts exit codes, written PDFs and the field values read back).
- Unit tests: Pester 5.x is required; Pester 6 is not supported. The test suite uses Pester 5 assertion
  syntax (Should -Be, Should -Throw, etc.). A bare `Invoke-Pester` loads the newest installed Pester, so
  always pin first (`Import-Module Pester -RequiredVersion 5.7.1`) and run each suite pass in a fresh
  pwsh process — a long-lived session can fail process-wide with iText `SetValue` NREs (ADR 0004, see
  `docs/analyses/ERROR_setvalue-nre/`). In test files, dot-source shared functions in one top-level
  `BeforeAll` and use a single `BeforeAll` per `Describe` (Pester 5 runs only one `BeforeAll` per block).
  See .vibe/references/testing-patterns.md.
  Tests use the real iText from `lib/` and temp output dirs — never mock iText, never write into `out/`.
- Fixtures live in `test/pdf-templates/`, `test/test-data/` and `test/test-mapping/`; tests
  reference them relative to `$PSScriptRoot`. Never add real PII — fixtures stay synthetic.
- XLSX coverage needs the `ImportExcel` module (both to write and to read the temporary
  workbooks). The suite covers the first-worksheet rule, a header-only sheet and a missing file;
  format dispatch in `FillPdf.ps1` (missing module, unsupported extension) still lacks tests.
- Every behavioral change gets a failing-first test (red-green-refactor, see
  `test-driven-development`).

## AI Assistant System (`.vibe/`)

The `.vibe/` directory is this project's AI setup. Vibe auto-loads `AGENTS.md` (this file);
the rest is used on demand:

- **`.vibe/skills/`** — project skill pack (loaded via the `skill` tool; lowercase `skills`
  is the directory Vibe discovers). All 20 skills are generic process skills and apply here.
  Most relevant for this repo:
  - `test-driven-development`, `debugging-and-error-recovery` — always for behavior changes
  - `code-review-and-quality`, `code-simplification` — before merge / when cleaning up
  - `security-and-hardening` — for anything touching untrusted PDFs, data files or paths
  - `documentation-and-adrs` — for design decisions (`docs/adr/`)
  - `git-workflow-and-versioning` — for commits/branches/PRs
  - `spec-driven-development`, `planning-and-task-breakdown`, `incremental-implementation` — for larger features
  - `source-driven-development` — when using iText/.NET APIs, verify against official docs (docs.microsoft.com, iText docs)
  - `using-agent-skills` — meta-skill for picking the right skill
  - Not applicable here and intentionally not shipped as references: web accessibility, web
    performance, service observability, web orchestration patterns.
- **`.vibe/agents/`** — three persona definitions (`code-reviewer.md`, `security-auditor.md`,
  `test-engineer.md`). Vibe does not auto-load markdown personas (it expects TOML profiles),
  so to use one: read the file and spawn a child agent, passing the file's contents as the
  child's instructions. The child returns a report; the main session presents it to the user.
  Personas never invoke other personas — recommendations go in the report.
- **`.vibe/references/`** — read when relevant:
  - `security-checklist.md` — CLI/PowerShell security checklist for this tool
  - `testing-patterns.md` — Pester patterns + the existing harness, with commands
  - `definition-of-done.md` — the standing bar every change must clear (tests pass, docs/ADR
    updated, security reviewed, human approval before merge)

### Removed on purpose

The `.vibe/` pack originally also contained `references/accessibility-checklist.md`,
`performance-checklist.md`, `observability-checklist.md`, and `orchestration-patterns.md`.
They were deleted: the first three are web-app-only (WCAG/Core Web Vitals/service telemetry —
this project has no UI or service), and the orchestration catalog described another harness's
slash commands and plugin layout. For a local CLI tool, "observability" means clean
`Write-Host`/`Write-Verbose` output and exit codes, and orchestration means the user (or a
spawned child agent) — not a persona — decides the next step.

## Definition of Done

Every change must clear `.vibe/references/definition-of-done.md`: runs under pwsh 7 and is
verified at runtime, covered by tests, scoped to the task, documented (comment-based help;
ADR for design decisions), security-reviewed for untrusted input, and human-approved before
merge.
