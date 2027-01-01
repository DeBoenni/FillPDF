# FillPDF — Agent Instructions

This file is auto-loaded by Vibe (and other agent harnesses) at the start of every session in
this project. Keep it current: when the stack, layout, or conventions change, update it.

## What This Project Is

FillPDF is a **PowerShell 7 tool that fills PDF AcroForm fields** using iText 9.8.1.1, which
is vendored unpacked into `lib/` (10 NuGet packages — the runtime-needed subset per ADR 0013 —, committed). Data comes from
semicolon-delimited CSV or from an Excel workbook (`.xlsx`, first worksheet only); XLSX input
needs the PowerShell module `ImportExcel`. There is no `.csproj`, no NuGet restore, and no
network access at runtime.

- Run the main script: `pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data
  test/test-data/data.csv -Mapping test/test-mapping/mapping.json -OutputDir out` — writes one
  filled PDF per data row. Swap in `test/pdf-templates/test_Notenzeugnis.pdf`,
  `test/test-data/test_Notenzeugnis.xlsx` and `test/test-mapping/mapping_Notenzeugnis.json`
  for the XLSX path (needs `ImportExcel`).
- Extended mapping (ADR 0007): `-Mapping`/`-Data` also take a raw JSON string or an object,
  and there is a new `-Variables` for per-run values. Object inputs only work when
  `FillPdf.ps1` runs in the calling process (ADR 0006), so call it in-process, e.g.
  `& ./FillPdf.ps1 -Template t.pdf -Data $rows -Mapping @{ 'Schulname' = @{ variable = 'SchoolName' }; 'Datum' = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' } } -Variables @{ SchoolName = 'Grundschule' } -OutputDir out`.
  Across a `pwsh -File` process boundary objects are stringified and rejected — pass a JSON
  string (`-Mapping ($mapping | ConvertTo-Json -Depth 10 -Compress)`) or a file path instead.
  Full guide with examples and constraints: `docs/mapping.md`.
- Run the main script's smoke test: `pwsh -File test/test_FillPDF.ps1` — runs `FillPdf.ps1`
  in a temp dir and asserts exit codes, written PDFs and the field values read back.
- Run unit tests (Pester 5.7.1; Pester 6 is not supported): pin the version and run the suite in a
  fresh process — `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"` — see
  `.vibe/references/testing-patterns.md`. The `.vibe/` config itself is guarded by the bash suite
  `test/vibe-config.tests.sh` (run `bash test/vibe-config.tests.sh`; see `docs/testing.md`).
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
  ConvertTo-FieldMap.ps1     # maps a data row to PDF field name -> value via a field/column map or extended spec (column/variable/env/value/concat/counter + dateFormat/separator/map), gains -Variables and -RowIndex
  ConvertTo-SafeOutputPath.ps1 # sanitizes an untrusted resolved output name to one safe segment under -OutputDir (ADR 0009)
  Set-PdfFormFields.ps1      # fills AcroForm fields of a PDF and writes the result to a new file
  Update-ChoiceFieldAppearances.ps1 # repairs negative first-Td baselines in /Ch appearance
                             # streams after SetValue (metric-centered; see ADR 0005)
lib/
  <PackageId>.<Version>/     # vendored NuGet packages, minimized to the TFM assets pwsh 7 can
                             # load (netstandard*, or best net4x as fallback); the .nupkg inside
                             # each folder keeps the full original package. Only the runtime-needed
                             # subset of the itext 9.8.1.1 closure stays vendored (10 packages,
                             # ADR 0013). BouncyCastle deliberately absent — see docs/adr/0001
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
  vibe-config.tests.sh       # bash guard suite for the .vibe/ config (49 tests; see docs/testing.md)
docs/adr/
  0001-....md                # architecture decision records, numbered; 0003 records the XLSX import,
                             # 0004 the per-run process isolation, 0005 the choice-field baseline repair
docs/specs/
  <slug>.md                  # approved feature specs (status DRAFT until human-approved, then Accepted)
docs/plans/
  <slug>/plan.md             # implementation plans; a single file is plan and task tracker at once
                             # (checkboxes are the only progress record)
docs/graphs/
  fillpdf-pipeline/          # curated, deterministic graphify graph of the pipeline plus the
                             # decisions/analyses around it (build_pipeline_graph.py, graph.json,
                             # graph.html, GRAPH_REPORT.md, sources.sha256 drift file)
docs/analyses/
  ERROR_*/                   # error/incident analyses with probe scripts — read first when debugging
docs/ai-workflow/            # visualization pages (HTML) for onboarding humans — not AI work
                             # knowledge; AI may edit them only on explicit human request
                             # (see the Knowledge map note)
docs/BACKLOG.md              # feature ideas and enhancements under consideration
tools/
  Check-GraphDrift.ps1       # manual pre-commit drift check for the curated graph (sources.sha256)
.vibe/                       # the AI assistant system for this project — see below
graphify-out/                # ephemeral full-repo graphify graph: gitignored, rebuilt per session,
                             # never committed — the committed graph lives in docs/graphs/
out/                         # generated PDFs (gitignored)
```

## Knowledge map — where AI-relevant docs live

One line per artifact. Every repo-relative path named in this section must exist (or be a
gitignored ephemeral dir) — enforced by `test/vibe-config.tests.sh`.

- `docs/graphs/fillpdf-pipeline/` — the curated, deterministic graphify graph: the fill pipeline
  plus the decision/analysis nodes around it. Rebuild (0 tokens, deterministic) with
  `python docs/graphs/fillpdf-pipeline/build_pipeline_graph.py`; query it with
  `graphify query "<question>" --graph docs/graphs/fillpdf-pipeline/graph.json` (install the
  `graphifyy` CLI first, see the graph README). Start at `docs/graphs/fillpdf-pipeline/README.md`
  and `docs/graphs/fillpdf-pipeline/GRAPH_REPORT.md`; drift against the sources is caught via the
  `docs/graphs/fillpdf-pipeline/sources.sha256` hashes, enforced by `test/GraphDrift.Tests.ps1`
  in the Pester suite (manual pre-commit check: `tools/Check-GraphDrift.ps1`).
- `docs/adr/` — architecture decision records, numbered 0001…: the "why" behind the code.
- `docs/specs/` — feature specs; status DRAFT until human-approved, then Accepted.
- `docs/plans/` — implementation plans; each `docs/plans/<slug>/plan.md` is plan and task tracker.
- `docs/analyses/` — error/incident analyses (`ERROR_*`, with probe scripts); read these first
  when debugging a known failure mode.
- `.vibe/references/` — workflow references: `.vibe/references/security-checklist.md`,
  `.vibe/references/testing-patterns.md`, `.vibe/references/definition-of-done.md`,
  `.vibe/references/delegation-workflow.md` (who does the work: subagent vs. session).
- `.vibe/agents/` — persona definitions (`.md`) plus matching TOML subagent profiles spawnable
  by config name.
- `graphify-out/` — ephemeral full-repo graph for ad-hoc whole-repo questions (via the
  `graphify`/`understand-*` skills); gitignored, rebuilt per session, never committed.
- Not AI knowledge: `docs/ai-workflow/` — visualization pages (HTML) for onboarding humans to
  the AI workflow. Agents do not load them as task knowledge (they are not part of the per-task
  load order in `.vibe/references/ai-workflow.md`); they may be read and updated only on
  explicit human request.

## Conventions

- **Functions** live in `functions/*.ps1`, one per file, with full comment-based help
  (`.SYNOPSIS` / `.DESCRIPTION` / `.PARAMETER` / `.OUTPUTS`) like `Import-iText.ps1`.
  Approved PowerShell verbs; `[CmdletBinding()]` on advanced functions.
- **Scripts** set `$ErrorActionPreference = 'Stop'`; user-facing errors go to
  `[Console]::Error.WriteLine("Error: ...")` with `exit 1`.
- **Documentation languages**: technical docs (code comments, ADRs, specs, plans, graphs,
  analyses) are English. User-facing docs are maintained in English as the canonical
  `README.md`, with translations in `READMEs/README.<lang>.md` (currently
  `READMEs/README.de.md`); every language variant carries a language-switcher header at
  the top linking to the others. User docs under `docs/` follow the same scheme: English is
  canonical at `docs/<name>.md`, translations live in `docs/de/<name>.md` (currently
  `docs/de/mapping.md`, `docs/de/pdf-field-types.md`, `docs/de/testing.md`,
  `docs/de/BACKLOG.md`). References from English docs point at the canonical English paths;
  references from German docs point at `docs/de/`.
- **Paths**: use `-LiteralPath` for anything user-supplied; `Resolve-Path` before acting on a
  path; never overwrite the input PDF — outputs go to the output directory only.
- **CSV** is semicolon-delimited; encoding is explicit (register
  `CodePagesEncodingProvider` before `GetEncoding`, cf. `Import-SemicolonCsv`).
- **XLSX** input is read by `Read-ExcelData` through the ImportExcel module's Import-Excel command, first worksheet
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
  shorthand) or an object with exactly one source key (`column`/`variable`/`env`/`value`/`concat`/`counter`)
  plus optional `dateFormat`/`separator`/`map`; `dateFormat`+`map` together throw. The mapping is
  declarative only — never evaluate it (no `"code"` property, no `Invoke-Expression`).
- **Custom output file names (ADR 0009)**: the mapping's reserved top-level key `_fileName` holds a
  normal entry that names each output PDF (e.g. `concat` of column + `counter` with `pad`); it is
  extracted before field validation, resolved per row with `-RowIndex`, then sanitized/capped/
  extension-normalized/containment-checked by `ConvertTo-SafeOutputPath` before joining under
  `-OutputDir`. `counter` (start, optional `pad`) is valid in any entry and resolves to
  `start + rowIndex - 1`. Without `_fileName` the naming stays `<TemplateName>_filled_<Row>.pdf`;
  a within-run name collision is a hard error.
- **Supported runtime (ADR 0006, ADR 0012)**: PowerShell 7.6 LTS (.NET 10) or pwsh 7.7.1+
  (.NET 11.0.1+), enforced via `#Requires -Version 7.6` plus a startup check
  (`Test-SupportedRuntime` in `FillPdf.ps1`) that rejects exactly .NET 11.0.0 (pwsh 7.7.0) —
  there iText can throw NullReferenceExceptions from a JIT miscompilation after enough
  layout calls (analysis: `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`;
  upstream fix dotnet/runtime #137392 shipped in .NET 11.0.1 and was verified by the
  2026-12-15 experiment `docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md`).
  Runs execute in-process on both supported lines. `-EncodingName` applies to CSV paths only.
- **Choice-field baselines**: after `SetValue`, `Set-PdfFormFields` calls
  `Update-ChoiceFieldAppearances`, which rewrites negative first-`Td` baselines in `/Ch`
  appearance streams to the metric-centered position (guarded by `y < 0` and
  corrected-`y` > current-`y`, so it is idempotent and self-disabling) — see ADR 0005.
- **In-process execution (ADR 0006)**: `FillPdf.ps1` runs directly in the calling
  process; object parameters (`-Data`/`-Mapping`/`-Variables`) are passed as live
  objects, no JSON serialization or child process is involved.

## Dependencies (`lib/`)

- To add/update a package: download the `.nupkg` from
  `https://api.nuget.org/v3-flatcontainer/<id>/<version>/<id>.<version>.nupkg`, verify it
  against the `.nupkg.sha512`, unpack to `lib/<PackageId>.<Version>/`, then minimize: keep
  only the `netstandard*` folders under the package's `lib/` (or the single highest `net4x`
  folder if it has no netstandard), and drop the ref/, runtimes/, build*/, analyzers/ folders
  and *.png files. Commit and record the change in a new ADR under `docs/adr/`. Full rationale:
  `docs/adr/0001-lib-nuget-vendoring-and-import.md`.
- `lib/` holds only the runtime-needed subset of the iText closure (ADR 0013): packages the
  pwsh 7 runtime itself provides (`System.*` facades, `System.Text.Json`,
  `System.Security.Cryptography.*`, `Microsoft.Extensions.Primitives`, …), duplicate versions
  and DLL-less placeholder packages are not vendored. Re-check against the pwsh runtime before
  removing more; on pwsh 7.6 the `Microsoft.Extensions.*` abstractions must stay in `lib/`.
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

- Default branch: `master` (release line); development happens on `dev` and feature
  branches (`feature/<slug>`) are cut from `dev` — see ADR 0015
  (`docs/adr/0015-branching-model-master-dev-feature.md`). Short imperative commit
  subjects (see history). Commits made through Vibe include the `Generated by Mistral
  Vibe` / `Co-Authored-By` trailer.
- Never commit `out/`, real filled PDFs, or real data files (`.gitignore` covers `out/`,
  `*.nupkg`, logs, IDE state).
- Record design decisions as ADRs in `docs/adr/` (use `documentation-and-adrs`).

## Testing

- Smoke harness: `pwsh -File test/test_FillPDF.ps1` (runs the entry point in a temp dir;
  asserts exit codes, written PDFs and the field values read back).
- Unit tests: Pester 5.x is required; Pester 6 is not supported. The test suite uses Pester 5 assertion
  syntax (Should -Be, Should -Throw, etc.). A bare `Invoke-Pester` loads the newest installed Pester, so
  always pin first (`Import-Module Pester -RequiredVersion 5.7.1`) and run each suite pass in a fresh
  pwsh process — on the supported runtimes repeated in-process passes are verified safe (ADR 0012,
  2026-12-15 experiment: 3 consecutive passes in one pwsh 7.7.1 process), and a fresh process keeps
  runs isolated from any regression (the old process-wide `SetValue` NREs occurred only on .NET 11.0.0,
  which is now rejected at startup — ADR 0006). In test files, dot-source shared functions in one top-level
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

The `.vibe/` directory is this project's AI setup (vibe-stack 1.0.0; installed file inventory
with sha256 hashes: `.vibe/manifest.json`). Vibe auto-loads `AGENTS.md` (this file); the rest is
used on demand:

- **`.vibe/skills/`** — project skill pack (loaded via the `skill` tool; lowercase `skills`
  is the directory Vibe discovers). 71 generic process skills (vibe-stack 1.0.0) apply here.
  Most relevant for this repo:
  - `test-driven-development`, `debugging-and-error-recovery` — always for behavior changes
  - `code-review-and-quality`, `code-simplification` — before merge / when cleaning up
  - `security-and-hardening` — for anything touching untrusted PDFs, data files or paths
  - `documentation-and-adrs` — for design decisions (`docs/adr/`)
  - `git-workflow-and-versioning` — for commits/branches/PRs
  - `spec-driven-development`, `planning-and-task-breakdown`, `incremental-implementation` — for larger features
  - `source-driven-development` — when using iText/.NET APIs, verify against official docs (docs.microsoft.com, iText docs)
  - `using-vibe-stack-skills` — meta-skill for picking the right skill
  - Deliberately not installed from the upstream pack (web/CI-focused): frontend-ui-engineering,
    api-and-interface-design, browser-testing-with-devtools, performance-optimization,
    ci-cd-and-automation — see `using-vibe-stack-skills`
- **`.vibe/agents/`** — six persona definitions with matching TOML subagent profiles (each
  `agent_type = "subagent"`): `code-reviewer`, `security-auditor`, `test-engineer`
  (project-specific) plus `delegate-worker`, `comment-hunter`, `interrogator`
  (stack-rendered). Vibe loads the TOML files (project-local `.vibe/` is read only when the
  folder is trusted); their `instructions` just point at the `.md` file, so the markdown
  stays the single source of truth. To use a persona manually, read the `.md` and spawn a
  child agent passing its contents as the child's instructions; as a subagent, the model
  spawns it by config name. `code-reviewer`, `security-auditor`, `comment-hunter` and
  `interrogator` are report-only (`write_file`/`edit` disabled, shell tools pinned to
  `permission = "ask"`; `interrogator` is additionally pinned to a specific model);
  `test-engineer` and `delegate-worker` keep the full tool set because they write files and
  run tests. The child returns a report; the main session presents it to the user. Personas
  never invoke other personas — recommendations go in the report.
- **Built-in `explore` subagent** — Vibe's read-only exploration subagent (shell grep plus
  file reading and skill loading). It is spawned by the model, not selectable as the session
  agent. Approach: delegate codebase searches to it ("find all callers of `ConvertTo-FieldMap`",
  "which ADRs constrain `Set-PdfFormFields`") and keep only its answer in the main context,
  instead of loading grep/read output into the main session. Use the TOML personas above for
  judgment work (review, audit, test design) that needs a report back.
- **Delegation and sessions** — which mechanism when: child agent / TOML subagent for subtasks,
  searches and reviews inside the current session; `start_session` (attached, `new_worktree`)
  for independent parts that need their own branch/PR; small coherent changes stay in the main
  session. Full decision table, pitfalls and the enforcing hooks:
  `.vibe/references/delegation-workflow.md` (spec draft: `docs/specs/delegation-workflow.md`).
- **`.vibe/hooks.toml`** + **`.vibe/hooks/`** — project hooks (loaded only when this folder is
  trusted; bash scripts (`.sh` + shared `lib.sh`, jq required — missing jq fails open with one
  warning) run in a fresh bash per event):
  - `session-context` (`session_start`) — injects branch + `git status` as context into new sessions
  - `run-tests-after-test-engineer` (`post_agent`, match `test-engineer`) — runs the Pester suite
    after each test-engineer subagent turn and reports pass/fail counts
  - `run-fast-checks` (`post_agent`, match `main`) — once per main-agent turn runs the project's
    fast check (`pwsh -NoProfile -File tools/Check-GraphDrift.ps1`); skips silently on a clean
    tree, a hard failure returns as a deny (retry message)
  - `guard-shell` (`pre_tool` on bash/git_bash/process_start, applies to subagents too) — denies
    force pushes, writes into `lib/` (ADR 0001), `Invoke-Expression`/`iex`/`eval`, `Install-Module`
    (ADR 0003) and `rm -rf` of the working tree; known false positive: grepping for the literal
    string `Invoke-Expression` is denied too — use a character class (`Invoke[-]Expression`)
  - `guard-shell-audit` (`post_tool` on shell tools) — log-only audit of commands mentioning
    protected dirs (`lib/`) to `.vibe/guard-audit.log`; never denies
  - `guard-file-write` (`pre_tool` on write_file/edit) — denies file writes into protected
    read-only dirs (`lib/`) by path identity
  - `guard-git-commit-push` (`pre_tool` on shell tools) — denies commits staging `out/`, `*.nupkg`,
    logs or real PDFs/data outside `test/`, and any push targeting `master` (PR + human approval)
  - all hook behavior is covered by `test/vibe-config.tests.sh` (49 tests)
- **`.vibe/references/`** — read when relevant:
  - `ai-workflow.md` — per-task load order: AGENTS.md + `git status` → curated graph query →
    the ADRs/specs/plans the graph edges point to → source + tests → `docs/analyses/` first
    on failure
  - `security-checklist.md` — CLI/PowerShell security checklist for this tool
  - `testing-patterns.md` — Pester patterns + the existing harness, with commands
  - `definition-of-done.md` — the standing bar every change must clear (tests pass, docs/ADR
    updated, security reviewed, human approval before merge)
  - `delegation-workflow.md` — when to use a subagent vs. a separate session, and which hooks
    enforce it
  - `session-handoff-template.md` — fill in at every task boundary and keep in the session
    scratchpad only (never committed): scope/decisions, `git status`, files changed,
    verification commands + outcomes, open questions/approvals

### Removed on purpose

The `.vibe/` pack originally also contained references/accessibility-checklist.md,
performance-checklist.md, observability-checklist.md, and orchestration-patterns.md.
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
