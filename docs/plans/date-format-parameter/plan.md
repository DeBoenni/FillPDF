# Implementation Plan: `-DateFormat` parameter for date-typed values (BACKLOG P0, „Daten & Eingabe“)

## Status

**On hold / abandoned — 2026-11-28 (user decision).** Option A is not merged
into `master`: the BACKLOG P0 date problem is to be solved by the broader
„Komplexeres Mapping supporten" feature (Option C — per-field properties in the
mapping, incl. a per-field date format; P0 entry in `docs/BACKLOG.md`), which is
a separate feature with its own plan.

A complete, tested Option A implementation is preserved on the local branch
`feature/date-format-parameter` @ `7665628` (branch kept, not deleted):
`-DateFormat` on `FillPdf.ps1` and `ConvertTo-FieldMap` via the helper
`functions/ConvertTo-DateString.ps1` (invariant culture; `DateTime`/
`DateTimeOffset` only; `Set-PdfFormFields` unchanged), ADR 0006, suite 52/52 and
smoke harness green — task evidence below. Reference/fallback only.

This file is plan and task tracker in one: the checkboxes below are the only
progress record; there is no separate todo file. Update this section and the
checkboxes as work proceeds, and record probe/test evidence inline under the
task that produced it. To resume after a session break: read this section, find
the first unchecked task, load the skill it names.

Session slicing for executing agents:

- Phases 1–2 in one session — the RED state (the failing tests) must never
  persist across a session boundary or a commit.
- Phases 3–5 in a second session.
- Phase 5 only after the human gate (see Decisions and Human Gates).

## Overview

Excel stores dates as serial numbers (days since 1899-12-30 plus a time
fraction), so `ImportExcel` returns date cells as `System.DateTime` — always
with a time component, midnight for pure dates. `ConvertTo-FieldMap` then
stringifies every value with `[string]`, which turns `2026-11-27 00:00:00` into
the culture-dependent `11/27/2026 00:00:00`, and `Set-PdfFormFields` writes that
verbatim into the PDF field. Confirmed end-to-end (2026-11-28, see „Confirmed
evidence“ below): in `test_Notenzeugnis_filled_25.pdf` the field `Datum` reads
back as `11/27/2026 00:00:00` instead of `27.11.2026`.

The fix (Option A, user decision 2026-11-28): an optional string parameter
`-DateFormat` — default empty, meaning off and fully backward compatible — on
`FillPdf.ps1` and `ConvertTo-FieldMap` only. (`Set-PdfFormFields` stays
unchanged: in the pipeline it only ever receives the string map produced by
`ConvertTo-FieldMap`, so a parameter there would be a no-op — discussed and
dropped 2026-11-28.) When non-empty, `-DateFormat` is a .NET date/time format
string (e.g. `dd.MM.yyyy`) applied with the invariant culture to date-typed
values (`DateTime`/`DateTimeOffset`) only. All other values — in particular
every string coming from a CSV file — pass through unchanged. The conversion
rules live in one new helper function, `functions/ConvertTo-DateString.ps1`,
used by `ConvertTo-FieldMap`, so no logic is duplicated.

## Architecture Decisions

1. **Option A (global `-DateFormat` on `FillPdf.ps1` + `ConvertTo-FieldMap`,
   shared helper)** over
   the alternatives (see „Alternatives“ in ADR 0006):
   - **B — `-DateFormat` only on `Set-PdfFormFields`, with `ConvertTo-FieldMap`
     passing raw values through instead of stringifying:** rejected, because it
     changes `ConvertTo-FieldMap`'s documented output contract ("Wert als
     Zeichenkette") and its tests; the `[string]` cast is where the type
     information is lost, so the format must be available no later than there.
   - **C — per-field formats in the mapping JSON** (e.g.
     `{ "Datum": { "column": "AusgDatum", "format": "dd.MM.yyyy" } }`):
     deferred as a future feature — documented as BACKLOG P3 (2026-11-28).
     Changes the mapping schema, the mapping validation in `FillPdf.ps1` and
     `ConvertTo-FieldMap`; only worth it when fields really need different
     formats.
   - **D — always format dates as `dd.MM.yyyy`, no parameter:** rejected per
     user decision 2026-11-28 — the default stays empty, so existing runs keep
     their current output (backward compatible).
2. **Type-based detection only:** `DateTime`/`DateTimeOffset` values are
   reformatted when `-DateFormat` is non-empty; everything else keeps the
   legacy `[string]` conversion. CSV input is always strings, so CSV behavior
   cannot change (user decision 2026-11-28: CSV strings are left untouched).
3. **Invariant culture** for `ToString(Format, InvariantCulture)`: the format
   string means the same on every machine, including culture-sensitive
   separators like `/`. A test switches `CurrentCulture` to prove it.
4. **Only `ConvertTo-FieldMap` takes the parameter.** It is the one place where
   the raw typed value still exists (its `[string]` cast is where the type
   information is lost), so it is where XLSX dates must be caught.
   `Set-PdfFormFields` stays unchanged (decision 2026-11-28): in the
   `FillPdf.ps1` pipeline its `-Data` is exactly the string map produced by
   `ConvertTo-FieldMap`, so a `-DateFormat` there would be a no-op. Direct
   callers who pass raw `DateTime` values to `Set-PdfFormFields` keep the legacy
   `[string]` behavior; they should pre-format via `ConvertTo-DateString` or go
   through `ConvertTo-FieldMap` (documented in ADR 0006 and the README).
5. **`FillPdf.ps1` forwards `-DateFormat` to `ConvertTo-FieldMap`.** The ADR 0004
   process-isolation relaunch forwards all bound parameters automatically
   (`$PSBoundParameters` loop); the end-to-end test in `FillPdf.Tests.ps1` runs
   the script as a child process and therefore covers the forwarding.
6. **Early validation of the format string:** `FillPdf.ps1` validates
   `-DateFormat` once after input validation by formatting a fixed probe
   `DateTime` through the helper, so a typo fails with a clean error and exit 1
   before any PDF is written. An invalid format must never surface as a raw
   .NET stack trace or name field values.
7. **Conventions:** one function per file, approved verb, `[CmdletBinding()]`,
   German comment-based help like the existing `functions/*.ps1`; 4-space
   indent; `$ErrorActionPreference = 'Stop'` in the script; failing-first
   Pester tests; real iText from `lib/`; temp output dirs only, never `out/`.

## Confirmed evidence (2026-11-28, probes in `$env:TEMP`, repo untouched)

- `Read-ExcelData` on `test/test-data/test_Notenzeugnis.xlsx`, row 25:
  `AusgDatum` = `System.DateTime 2026-11-27 00:00:00.000`,
  `GebDatum` = `System.DateTime 2000-01-01 00:00:00.000`;
  `[string]` of the value → `11/27/2026 00:00:00` (CurrentCulture de-DE —
  PowerShell's string conversion does not even follow the UI culture here).
- End-to-end `FillPdf.ps1` (child process, `-NoFlatten`) on the real Notenzeugnis
  fixtures: 25 PDFs in ~3 s; `Datum` in `test_Notenzeugnis_filled_25.pdf` =
  `11/27/2026 00:00:00`, `geboren am` = `01/01/2000 00:00:00`. → an end-to-end
  Pester test on the real fixtures is cheap (~3 s).
- Same defect recorded as side observation in
  `docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`.

## Tasks

### Phase 1 — RED (failing-first tests)

- [x] **Task 1: Add the failing tests on all surfaces** — skill:
      `test-driven-development`
  - `test/ConvertTo-FieldMap.Tests.ps1`: `DateTime` column value with
    `-DateFormat 'dd.MM.yyyy'` → `'27.11.2026'`; same value without
    `-DateFormat` → legacy `[string]` result; a date-looking *string* column
    (`'27.11.2026'`) stays untouched even with `-DateFormat` set; `null` → `''`.
  - `test/Set-PdfFormFields.Tests.ps1` is intentionally untouched:
    `Set-PdfFormFields` keeps its current contract (string map in, `[string]`
    conversion, `/Btn` slash-strip); its existing tests are the regression
    guard that the change does not leak into the filling stage.
  - `test/FillPdf.Tests.ps1`: end-to-end child-process run on the real
    Notenzeugnis fixtures (`test_Notenzeugnis.pdf` + `test_Notenzeugnis.xlsx` +
    `mapping_Notenzeugnis.json`) with `-DateFormat 'dd.MM.yyyy' -NoFlatten` →
    `Datum` in `test_Notenzeugnis_filled_25.pdf` = `'27.11.2026'`,
    `geboren am` = `'01.01.2000'` (read back via iText); a second run without
    the flag → `Datum` still contains `00:00:00` (proves default off; the run
    goes through the isolation relaunch, so forwarding is covered). Also a run
    with an invalid `-DateFormat` → exit 1, stderr names `-DateFormat`, and no
    PDF is written.
  - New `test/ConvertTo-DateString.Tests.ps1`: written now *without* the
    dot-source of the not-yet-existing function file (precedent: choice-field
    plan Task 2 — dot-sourcing a missing file fails the whole file in
    `BeforeAll`; the dot-source line is added in Task 2). Every `It` fails with
    „command not found“ — that is the RED state for the helper.
  - Acceptance: the focused test files fail for the right reasons (unknown
    parameter `-DateFormat`, or wrong value read back); all pre-existing tests
    stay green.
  - Verification: `Invoke-Pester -Path ./test -Output Detailed` → RED for the
    new tests only; record counts inline here.
  - Dependencies: none. Files: the three existing test files + the new
    `test/ConvertTo-DateString.Tests.ps1`. Scope: M.

### Checkpoint: RED confirmed

- [x] New tests fail with "parameter not found" / wrong read-back value (2026-11-28: full suite `Invoke-Pester -Path ./test` = 37 passed / 9 failed / 0 skipped; the 9 failures are exactly the new tests — 4x ConvertTo-DateString CommandNotFoundException, 3x ConvertTo-FieldMap ParameterBindingException 'DateFormat', 2x FillPdf -DateFormat e2e (exit 1 on unknown parameter, '*invalid -DateFormat*' not matched); all 37 pre-existing tests green);
      pre-existing suite green. Evidence (counts) recorded inline.

### Phase 2 — GREEN (implementation)

- [x] **Task 2: Implement the helper and the three parameters** — skill:
      `test-driven-development` (GREEN step)
  - New `functions/ConvertTo-DateString.ps1`: `ConvertTo-DateString -Value
    <object> -Format <string>`; `null` → `''`; `DateTime`/`DateTimeOffset` with
    non-empty `-Format` → `ToString($Format, [CultureInfo]::InvariantCulture)`
    wrapped in try/catch → clean `throw "invalid -DateFormat '...'"` on
    `FormatException`; everything else (or empty `-Format`) → legacy
    `[string]$Value`. German comment-based help (`.SYNOPSIS`/`.DESCRIPTION`/
    `.PARAMETER`/`.OUTPUTS`), `[CmdletBinding()]`.
  - `functions/ConvertTo-FieldMap.ps1`: new `[string]$DateFormat = ''`;
    each non-null value goes through `ConvertTo-DateString -Value … -Format
    $DateFormat` instead of `[string]$…`; help updated.
  - `FillPdf.ps1`: new `[string]$DateFormat = ''` parameter + `.PARAMETER`
    help; validate it once after the input validation (probe-format a fixed
    `DateTime`, e.g. 2026-11-27, through the helper — a bad format exits 1
    before any PDF is written); pass `-DateFormat` to `ConvertTo-FieldMap` in
    the row loop. `Set-PdfFormFields` is not modified.
  - Test wiring: add the dot-source of `functions/ConvertTo-DateString.ps1` to
    the `BeforeAll` of `test/ConvertTo-DateString.Tests.ps1` and
    `test/ConvertTo-FieldMap.Tests.ps1` (only now that the file exists).
  - Acceptance: all Phase 1 tests green, including the end-to-end Notenzeugnis
    run (`Datum` = `27.11.2026`).
  - Verification: `Invoke-Pester -Path ./test -Output Detailed` (full suite) and
    `pwsh -File test/test_FillPDF.ps1` (smoke harness) green; one manual
    `FillPdf.ps1` run on the Notenzeugnis fixtures with
    `-DateFormat 'dd.MM.yyyy'` into a temp dir, `Datum` read back = `27.11.2026`.
  - Dependencies: Task 1. Files: `functions/ConvertTo-DateString.ps1` (new),
    `functions/ConvertTo-FieldMap.ps1`, `FillPdf.ps1`, the `BeforeAll` lines of
    two test files. Scope: M.

### Checkpoint: GREEN confirmed

- [x] Full suite green; smoke harness green; manual end-to-end run shows (2026-11-28: full suite `Invoke-Pester -Path ./test` = 46 passed / 0 failed / 0 skipped; smoke harness `pwsh -File test/test_FillPDF.ps1` = 'All checks passed.'; manual Notenzeugnis run with `-DateFormat 'dd.MM.yyyy'` into a temp dir → `Datum` = `27.11.2026`, `geboren am` = `01.01.2000` read back via iText. Note: `test/Set-PdfFormFields.Tests.ps1` also dot-sources the new helper in its BeforeAll, because it calls `ConvertTo-FieldMap` directly)
      `Datum` = `27.11.2026`. Evidence recorded inline.

### Phase 3 — Hardening tests

- [x] **Task 3: Fill in the helper unit tests and edge cases** — skill:
      `test-driven-development`
  - `test/ConvertTo-DateString.Tests.ps1`: `dd.MM.yyyy` on a date with a time
    component drops the time (`2026-11-27 14:30` → `27.11.2026`); a format
    with time (`dd.MM.yyyy HH:mm`) keeps it; invariant-culture proof — set
    `CurrentCulture` to `de-DE`, format `dd/MM/yyyy` must still yield
    `27/11/2026` (restore the culture afterwards); `DateTimeOffset` handled;
    non-date values (int, string) pass through as `[string]`; `null` → `''`;
    empty `-Format` on a `DateTime` → legacy `[string]` result; invalid format
    (e.g. `Q`) → throws a clean message naming `-DateFormat`, without field
    values.
  - Acceptance: all green; no skipped tests.
  - Verification: `Invoke-Pester -Path ./test/ConvertTo-DateString.Tests.ps1 -Output Detailed`.
  - Dependencies: Task 2. Files: `test/ConvertTo-DateString.Tests.ps1`. Scope: S.

### Phase 4 — Documentation (Definition of Done)

- [x] **Task 4: ADR 0006 and repo docs** — skill: `documentation-and-adrs`
  - New `docs/adr/0006-add-dateformat-parameter-for-datetime-values.md` in the
    0001–0005 style (Status/Context/Decision/Consequences/Alternatives):
    context = root cause + confirmed evidence; decision = Option A as above
    (helper, invariant culture, type-based detection, `-DateFormat` on
    `FillPdf.ps1` + `ConvertTo-FieldMap` only — `Set-PdfFormFields` unchanged,
    empty default, early validation); alternatives = B (passthrough to
    `Set-PdfFormFields` only), C (per-field mapping formats → BACKLOG P3),
    D (always-on default) with reasons;
    consequences = backward compatible default, CSV untouched, forwarding
    through the isolation relaunch, invalid format fails before the first
    write.
  - `docs/BACKLOG.md`: annotate the P0 entry with the implemented fix and
    ADR 0006 (removal of the entry and the P0 count fix 1 → 0 happen only at the
    Phase 5 gate, with approval — precedent of the choice-field plan).
  - `AGENTS.md`: add `ConvertTo-DateString.ps1` to the `functions/` layout
    listing; add a conventions bullet (`-DateFormat`, type-based, invariant
    culture, default empty — see ADR 0006); add `-DateFormat 'dd.MM.yyyy'` to
    the Notenzeugnis XLSX example command.
  - `README.md`: parameter table row for `-DateFormat`; a bullet in the XLSX
    section (date cells arrive as `DateTime` incl. time; `-DateFormat` formats
    them, e.g. `dd.MM.yyyy`; CSV strings are never reformatted); a row in the
    functions table; an error-table row for the invalid-format message.
  - Verification: docs describe the current state in timeless language; DoD
    checklist (`.vibe/references/definition-of-done.md`) walked; comment-based
    help reviewed against `functions/Import-iText.ps1`.
  - Dependencies: Tasks 2–3 (the decision must be proven). Files:
    `docs/adr/0006-*.md`, `docs/BACKLOG.md`, `AGENTS.md`, `README.md`. Scope: M.

### Checkpoint: Documentation complete

- [x] DoD walked (2026-11-28): runtime-verified under pwsh 7.7 (manual Notenzeugnis run → `Datum` = `27.11.2026`), failing-first tests recorded (RED 9 failed / 37 passed → GREEN 46/46 + smoke harness), scoped to the task, documented (comment-based help on `ConvertTo-DateString`, ADR 0006, BACKLOG annotation, AGENTS.md layout/conventions/example, README parameter/XLSX/functions/error tables), security-reviewed (only `DateTime`/`DateTimeOffset` are reformatted — strings/CSV untouched; format string validated upfront and never evaluated; error messages name only `-DateFormat`, never field values — test-asserted; no value logging; no lib/ changes),
      scoped to the task, documented (help + ADR 0006 + BACKLOG + AGENTS.md +
      README), security-reviewed (untrusted input: only typed values are
      reformatted, format string validated early, errors carry no field values,
      no logging of values).

### Phase 5 — Ship (human gate)

- [x] **Task 5: Present evidence, commit on the feature branch, merge only with (2026-11-28: evidence presented, approved "commit, keep BACKLOG entry"; atomic commit `dbc4cff` on `feature/date-format-parameter` — 12 files, +717/−13, Vibe trailer; BACKLOG P0 entry kept annotated, P0 count unchanged; secrets scan clean; post-commit re-run on the committed tree: suite 52/52, smoke harness green, tracked tree clean (`docs/graphs/` untracked was pre-existing and not committed). Merge to `master` and branch deletion remain a separate, explicit decision — not done)
      approval** — skill: `git-workflow-and-versioning`
  - Human gate first: present the GREEN evidence (suite + smoke + manual
    end-to-end) and the full diff; commit only after approval.
  - One atomic commit on `feature/date-format-parameter` (code + tests + docs +
    this plan file and the BACKLOG changes, which are already on the branch)
    with the Vibe trailer, style of the previous feature commits on `master`.
  - BACKLOG P0 entry removal and P0 count 1 → 0 only with explicit approval.
  - Merge `feature/date-format-parameter` back to `master` and delete the
    branch afterwards only as a separate, explicit decision — the branch stays
    short-lived per the git-workflow skill.
  - Verification: after the commit, `git status` clean; full suite and smoke
    harness re-run on the committed tree.
  - Dependencies: Tasks 1–4 and the approval. Files: all of the above. Scope: S.

## Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Culture-dependent output on other machines | `dd.MM.yyyy` works, formats with `/` would not | Invariant culture in the helper + a test that switches `CurrentCulture` to `de-DE` and still expects `27/11/2026` for `dd/MM/yyyy` |
| The isolation relaunch (ADR 0004) drops `-DateFormat` | Parameter silently ignored in real runs | Forwarding is automatic via the `$PSBoundParameters` loop; covered by the end-to-end test in `FillPdf.Tests.ps1`, which runs the script as a child process |
| Invalid format string crashes mid-run with a raw .NET error | Ugly stderr, partial outputs | `FillPdf.ps1` validates `-DateFormat` once upfront via a probe format → clean error, exit 1, no PDF written; helper wraps `FormatException`; error-path test in `FillPdf.Tests.ps1` |
| CSV regression (date-looking strings reformatted) | Changed output for CSV users | Type-based detection only — strings never match; guard test: string `'27.11.2026'` unchanged with `-DateFormat` set |
| Breaking existing callers of `ConvertTo-FieldMap` | Scripts against the old signature break | Optional parameter with default `''` = previous behavior; legacy-behavior test guards it |
| Direct call of `Set-PdfFormFields` with raw `DateTime` values keeps the legacy string | The original symptom stays reachable on that path | `Set-PdfFormFields` is unchanged by design; documented in ADR 0006 + README: it takes a string map — typed values go through `ConvertTo-FieldMap` / `ConvertTo-DateString` first |
| A `DateTime` value lands in a `/Btn` field | Nonsense input, but must not crash | Conversion happens before the slash-strip; no crash; not a real scenario, not tested |
| Security: format string or cell values in error messages | Leakage of row data | Error messages name only the `-DateFormat` value (caller's own input), never field values; no logging of values (security checklist) |

## Decisions and Human Gates

Decisions (made during planning with the user, 2026-11-28 — do not re-open
while implementing):

- Default of `-DateFormat` is empty = off; fully backward compatible.
- `-DateFormat` lives only on `FillPdf.ps1` and `ConvertTo-FieldMap`;
  `Set-PdfFormFields` is unchanged (discussed and dropped 2026-11-28: in the
  pipeline it receives only the strings produced by `ConvertTo-FieldMap`).
- Global per-run format now (Option A); per-field formats in the mapping
  (Option C) are a documented future feature (BACKLOG P3, added 2026-11-28).
- CSV strings are never touched — detection is type-based (`DateTime` /
  `DateTimeOffset` only).
- Format strings are interpreted with the invariant culture.

Human gates (blocking; approval is never assumed):

- BACKLOG P0 removal (in Task 4/5): remove the entry and fix the P0 count
  1 → 0 only with approval; without approval, keep the entry annotated with the
  fix and ADR 0006.
- Ship (Task 5): present evidence and diff; commit only after approval
  (Definition of Done: human approval before merge/commit).
