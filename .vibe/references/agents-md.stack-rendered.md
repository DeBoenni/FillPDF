# FillPDF — Agent Instructions

This file is auto-loaded by Vibe (and other agent harnesses) at the start of every session in
this project. Keep it current: when the stack, layout, or conventions change, update it.

## What This Project Is

FillPDF is a PowerShell 7 tool that fills PDF AcroForm fields using iText 9.8.1.1, vendored unpacked into lib/ (10 NuGet packages — the runtime-needed subset per ADR 0013 —, committed). Data comes from semicolon-delimited CSV or from an Excel workbook (.xlsx, first worksheet only, via the external ImportExcel module). It writes one filled PDF per data row. There is no .csproj, no NuGet restore, and no network access at runtime.

- Run/build the project: `pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data test/test-data/data.csv -Mapping test/test-mapping/mapping.json -OutputDir out`
- Run the tests: `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"` (runner: Pester 5.7.1 (pinned via Import-Module -RequiredVersion; Pester 6 is not supported) — see `.vibe/references/testing-patterns.md`)

## Layout

```
FillPdf.ps1                  # entry point: dot-sources functions/*.ps1, writes one filled PDF per data row
AGENTS.md                    # this file
CONSTRAINTS.md               # rendered at init: the measurable quality floor
README.md, READMEs/          # user docs: English canonical + German translation
functions/                   # 12 dot-sourced functions (Import-iText, Set-PdfFormFields, ConvertTo-FieldMap, Resolve-Mapping, ...)
lib/                         # 127 files: vendored iText 9.8.1.1 NuGet packages (10 packages, ADR 0013) — read-only
test/                        # Pester suite: 15 *.Tests.ps1 + test_FillPDF.ps1 smoke harness
  pdf-templates/ (5)         # AcroForm templates (synthetic fixtures)
  test-data/ (5)             # CSV/XLSX data (synthetic, never real PII)
  test-mapping/ (6)          # field-mapping JSON fixtures
tools/                       # Check-GraphDrift.ps1 + tooling (2 files)
docs/                        # 104 files
  adr/ (13)                  # architecture decision records 0001…
  specs/ (4), plans/ (6)     # feature specs, implementation plans
  analyses/ (63)             # ERROR_* incident analyses with probe scripts
  graphs/ (7)                # curated graphify graph (fillpdf-pipeline/)
  de/ (4), ai-workflow/ (3)  # German doc translations; human-only HTML pages
  mapping.md, testing.md, pdf-field-types.md, BACKLOG.md
.vibe/                       # AI assistant system (skills/, agents/, hooks/, references/)
.gitignore
```

## Knowledge map — where AI-relevant docs live

One line per artifact. Every repo-relative path named in this section must exist (or be a
gitignored ephemeral dir) — enforced by the vibe-config guard tests.

- `docs/adr/` — architecture decision records, numbered 0001… (the why behind the code)
- `docs/specs/` — feature specs (DRAFT until human-approved, then Accepted)
- `docs/plans/` — implementation plans; each docs/plans/<slug>/plan.md is plan and task tracker
- `docs/analyses/` — error/incident analyses (ERROR_*, with probe scripts); read first when debugging a known failure mode
- `docs/graphs/fillpdf-pipeline/` — the curated, deterministic graphify graph (graph.json, GRAPH_REPORT.md, sources.sha256 drift file)
- `docs/BACKLOG.md` — feature ideas and enhancements under consideration

- `CONSTRAINTS.md` (repo root) — the measurable quality floor (numbers + enforcing commands),
  maintained by `constraint-driven-development`. Read it before writing code; never weaken it
  to make a change pass. The Definition of Done below points at it.

- `.vibe/references/` — workflow references: `ai-workflow.md` (per-task load order),
  `delegation-workflow.md` (who does the work: subagent vs. session), `definition-of-done.md`
  (the standing quality bar), `security-checklist.md`, `testing-patterns.md`,
  `performance-checklist.md`, `accessibility-checklist.md`, `observability-checklist.md`,
  `session-handoff-template.md` (task boundaries; scratchpad only, never committed).
- `.vibe/agents/` — persona definitions (`.md`) plus matching TOML subagent profiles spawnable
  by config name: code-reviewer, security-auditor, test-engineer, delegate-worker, comment-hunter, interrogator.
- `graphify-out/` — ephemeral full-repo graph for ad-hoc whole-repo questions (via the
  `graphify`/`understand-*` skills); gitignored, rebuilt per session, never committed.


## Conventions

PowerShell 7+ everywhere (#Requires -Version 7.0); functions live in functions/*.ps1, one per file, with full comment-based help (.SYNOPSIS/.DESCRIPTION/.PARAMETER/.OUTPUTS) and approved PowerShell verbs. Scripts set $ErrorActionPreference = 'Stop'; user-facing errors go to [Console]::Error.WriteLine("Error: ...") with exit 1. Use -LiteralPath for anything user-supplied; Resolve-Path before acting on a path; never overwrite the input PDF — outputs go to the output directory only. CSV is semicolon-delimited with explicit encoding; XLSX input is read via ImportExcel\Import-Excel (first worksheet only) and -EncodingName applies to CSV only. iText types may only be used after Import-iText has run; checkbox/radio values use PDF name notation (/Yes, /Off). Technical docs are English; user-facing docs are English canonical (README.md, docs/<name>.md) with German translations under READMEs/ and docs/de/.

## Security

Follow `.vibe/references/security-checklist.md` (threat model, input validation, output-path containment, secrets/PII, dependency supply chain): threat model,
input validation, output-path containment, secrets/PII, dependency supply chain.
Hard rules: no secrets or real PII in code/logs/commits; no evaluation of input data as code;
clean error messages without stack traces.

## Git

- Default branch: `master`. Commit style: short imperative subjects (see history); commits made through Vibe include the Generated by Mistral Vibe trailer.
  Merge policy: pull request + human approval before merge.
- Commit policy: agent-commits-per-slice — who may create commits. `pr-human-approval` (default):
  the agent commits on feature branches, the human merges via PR. `agent-commits-per-slice`:
  the agent commits after each verified slice. `human-commits-only`: the agent never commits;
  it leaves a clean, verified working tree. The `guard-git-commit-push` hook enforces this,
  and pushing to the default branch is always denied (pull request + human approval before merge). The user can
  override the policy for a session in a prompt.
- Never commit build output, logs, or real data files (see the `guard-git-commit-push` hook).
- Record design decisions as ADRs (use `documentation-and-adrs`).

## Testing

- Test suite: `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"`; runner: Pester 5.7.1 (pinned via Import-Module -RequiredVersion; Pester 6 is not supported). Test files and fixtures:
  see `.vibe/references/testing-patterns.md`.
- Fixtures stay synthetic — never real personal data.
- Every behavioral change gets a failing-first test (red-green-refactor, see
  `test-driven-development`).
- The vibe-config guard tests (`test/vibe-config.tests.sh`, run with `bash test/vibe-config.tests.sh`)
  protect the `.vibe/` config itself; they register zero tests when `.vibe/` is absent.

## AI Assistant System (`.vibe/`)

The `.vibe/` directory is this project's AI setup. Vibe auto-loads `AGENTS.md` (this file);
the rest is used on demand:

- **`.vibe/skills/`** — the process skill pack (loaded via the `skill` tool). All skills are
  generic process skills and apply here; `using-vibe-stack-skills` is the meta-skill for picking
  the right one.
- **`.vibe/agents/`** — persona definitions (`code-reviewer, security-auditor, test-engineer, delegate-worker, comment-hunter, interrogator`, each `.md` + `.toml`). The
  TOML profiles make the personas spawnable by config name; their `instructions` just point
  at the `.md`, so the markdown stays the single source of truth. Reviewer/auditor profiles
  are report-only (`write_file`/`edit` disabled, shell tools `permission = "ask"`);
  `test-engineer` keeps the full tool set because it writes tests and runs the suite. Personas
  never invoke other personas — recommendations go in the report.
- **Built-in `explore` subagent** — read-only exploration (grep + file reads + skills).
  Delegate codebase searches to it and keep only its answer in the main context.
- **Delegation and sessions** — child agent / persona subagent for subtasks, searches and
  reviews inside the current session; `start_session` (attached, `new_worktree`) for
  independent parts that need their own branch/PR; small coherent changes stay in the main
  session. Every spawn message states the task and the expected report (minimum 40
  characters). Decision table and pitfalls: `.vibe/references/delegation-workflow.md`.
- **`.vibe/hooks.toml`** + **`.vibe/hooks/`** — project hooks, written in bash and run as
  `bash .vibe/hooks/<Name>.sh` (fresh process per event, JSON payload on stdin, answer via exit
  code + stdout, fail open on error). Prerequisite: bash where Vibe runs sessions —
  Git Bash on Windows (ships with Git for Windows), bash on Linux/macOS:
  `session-context` (session_start: branch + `git status` into new sessions),
  `guard-shell` and `guard-git-commit-push` (pre_tool deny matrices — command-shaped rules
  only: force-push, root deletes, `eval`/`iex`, forbidden commands and staged files,
  pushes to the default branch), `guard-file-write` (pre_tool on `write_file`/`edit`:
  denies writes into protected read-only dirs by path identity — the primary protected-dir
  enforcement), `guard-shell-audit` (post_tool on the shell tools: log-only, never denies),
  `run-fast-checks` (post_agent match `main`: the fast-check command once per main-agent
  turn, not after every edit — a hard failure returns as a deny, which post_agent injects as
  a retry message so the agent fixes its own output; the command must complete in seconds,
  never the full test suite; a commented-out post_tool per-edit alternative with path filter
  and debounce sits in `hooks.toml` — see `CONSTRAINTS.md`) and
  `run-tests-after-test-engineer` (post_agent). All hook behavior is covered by the
  vibe-config guard tests.
- **`.vibe/references/`** — `ai-workflow.md` (per-task load order: AGENTS.md + `git status` →
  graph/decision docs → source + tests → analyses on failure), `security-checklist.md`,
  `testing-patterns.md`, `definition-of-done.md`, `delegation-workflow.md`,
  `performance-checklist.md`, `accessibility-checklist.md`, `observability-checklist.md`,
  `session-handoff-template.md`.

## Definition of Done

Every change must clear `.vibe/references/definition-of-done.md`: verified at runtime,
covered by tests, scoped to the task, documented (ADR for design decisions),
security-reviewed, and human-approved before merge.
