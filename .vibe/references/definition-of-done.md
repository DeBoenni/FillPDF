# Definition of Done — FillPDF

A standing, project-wide bar that every change must clear before it counts as done. Unlike
acceptance criteria, which vary per task and answer "did we build the right thing?", the
Definition of Done is the same every time and answers "is this finished to our standard?".

## Definition of Done vs. Acceptance Criteria

| | Acceptance Criteria | Definition of Done |
|---|---|---|
| Scope | Specific to one task or spec | Applies to every change |
| Changes | Different for each item | Fixed and reused |
| Answers | "Did we build *this thing*?" | "Is it *ready*?" |
| Owner | Defined when planning the task | Defined once for the project |
| Example | "Checkbox fields accept `/Yes` notation from CSV" | "Tests pass, no regressions, docs updated" |

A task is done only when **its** acceptance criteria are met **and** the standing Definition
of Done is satisfied.

## The Standing Checklist

Apply this to every change before declaring it done.

### Correctness
- [ ] All acceptance criteria for the task are met
- [ ] Code runs and behaves as intended under **pwsh 7**, verified at runtime — not just read
- [ ] New behavior is covered by tests that fail without the change and pass with it
      (`*.Tests.ps1` in `test/`; the entry point end-to-end via the `test/test_FillPDF.ps1`
      smoke harness — see `.vibe/references/testing-patterns.md`)
- [ ] Existing tests still pass; no regressions (`Invoke-Pester -Path ./test` using the project's supported Pester 5.x version; see .vibe/references/testing-patterns.md)
- [ ] Edge cases and error paths are handled: missing files, PDF without AcroForm, unknown
      field names, malformed CSV, empty data rows, unsupported data file extensions, missing
      `ImportExcel` module — clean stderr message + exit 1

### Quality
- [ ] Code reveals intent through naming and structure; comment-based help (`.SYNOPSIS`,
      `.DESCRIPTION`, `.PARAMETER`) present for every new function, matching
      `functions/Import-iText.ps1`
- [ ] No duplicated business logic
- [ ] No dead code, debug output, or commented-out blocks left behind
- [ ] Changes are scoped to the task; no unrelated refactors snuck in
- [ ] Style matches the repo: 4-space indent, approved verbs, `-LiteralPath` for
      user-supplied paths, `$ErrorActionPreference = 'Stop'` in scripts

### Integration
- [ ] Change works when loaded the way the entry point loads it: `FillPdf.ps1` dot-sources
      `functions/*.ps1` and calls `Import-iText` — new functions must survive that flow
- [ ] `Import-iText` stays idempotent and must still run before any iText type is used
- [ ] Output PDFs are written to the output directory only; the input PDF is never modified
- [ ] Backward compatibility considered for any change to function signatures in `functions/`

### Documentation
- [ ] User-facing behavior (parameters, exit codes) documented in comment-based help
- [ ] Architectural decisions worth preserving are recorded as an ADR in `docs/adr/`
      (numbered, following `0001-lib-nuget-vendoring-and-import.md`; see `documentation-and-adrs`)
- [ ] Documentation describes the current state in timeless language, not the change history
- [ ] `AGENTS.md` updated if the change affects conventions, layout, or commands

### Ship-readiness
- [ ] Security implications reviewed for untrusted input (PDFs, data files, mappings, paths) — see
      `.vibe/references/security-checklist.md` and `security-and-hardening`
- [ ] No secrets or real PII in code, logs, fixtures, or commits (`test/test-data/*.csv` and
      `*.xlsx` stay synthetic)
- [ ] Vendored-dependency changes (anything under `lib/`) verified against the `.nupkg.sha512`
      and recorded in an ADR
- [ ] The human has reviewed and approved before merge/commit

## How to Apply

- **Per task**: confirm Correctness and Quality before checking the task off.
- **Per feature**: confirm Integration and Documentation before considering the feature complete.
- **Per change**: Ship-readiness is the floor — no exceptions for "small" changes.

Tailor the list to the project once, then reuse it unchanged. A Definition of Done that is
renegotiated every sprint is not a Definition of Done.

## Red Flags

- "It's done, I just haven't run it yet": unverified work is not done.
- "Tests pass" used as a synonym for done while docs, regressions, or runtime verification are skipped.
- A different bar applied depending on deadline pressure.
- Acceptance criteria treated as the whole bar, with no standing quality floor.
- "Done" declared before human review on changes that need it.
- Real data (a real filled PDF, a real CSV or XLSX file) committed "just as a sample".
