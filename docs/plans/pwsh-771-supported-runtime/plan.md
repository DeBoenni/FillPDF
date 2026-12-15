# Implementation Plan: supported runtime — pwsh 7.6 LTS + pwsh 7.7.1+ (.NET 11.0.1+), reject .NET 11.0.0 exactly

## Status

**In progress — started 2026-12-16.** Spec: `docs/specs/pwsh-771-supported-runtime.md`
(Accepted 2026-12-16, answers locked at its bottom). Decision to be recorded as ADR 0012.
Evidence: verification experiment
`docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md` (GREEN),
committed as `85be0a7` on this branch `feature/pwsh-771-supported-runtime`
(cut from `feature/english-user-docs` @ `e0dd4d7`).

This file is plan and task tracker in one: the checkboxes below are the only progress
record. Update them as work proceeds.

## Tasks

- [x] Task 1 — experiment run + recorded + committed (`85be0a7`: plan file + two probe
      scripts under `docs/analyses/ERROR_setvalue-nre/`).
- [x] Task 2 — spec + this plan (BACKLOG trail rule), committed.
- [x] Task 3 — RED: `test/Test-SupportedRuntime.Tests.ps1` written first, failed 6/6
      (function did not exist).
- [x] Task 4 — GREEN: `functions/Test-SupportedRuntime.ps1` + guard in `FillPdf.ps1`
      (after the function library is loaded, before iText) + `.NOTES` update in
      `FillPdf.ps1`. New tests 6/6 green; `FillPdf.Tests.ps1` still 24/24.
- [x] Task 5 — ADR 0012 (new) + ADR 0006 status superseded-in-part.
- [x] Task 6 — curated graph: nodes/edges for ADR 0012 + spec + plan + experiment added
      to `build_pipeline_graph.py`, rebuilt with `graphifyy` 0.9.55 (two runs,
      byte-identical `graph.json`; 49 nodes / 75 edges), `sources.sha256` regenerated
      (29 entries); `tools/Check-GraphDrift.ps1` OK; full Pester suite 197/197 green in a
      fresh pwsh 7.7.1 process; smoke harness `test_FillPDF.ps1` all checks passed.
- [x] Task 7 — user docs + knowledge layer: `README.md`, `READMEs/README.de.md`,
      `docs/testing.md`, `docs/de/testing.md`, `.vibe/references/testing-patterns.md`,
      `AGENTS.md` (supported-runtime + testing bullets), Resolution note in
      `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`, BACKLOG completed
      entries (EN `docs/BACKLOG.md`, DE `docs/de/BACKLOG.md`), follow-up note in the
      experiment file. Full Pester suite re-run after these edits: 197/197 green.
- [x] Task 8 — committed on this branch (code/ADR/graph commit `5ebaefe`, docs commit
      follows); evidence presented to the human; `master` merge awaits approval.

## Human gates (blocking; approval is never assumed)

- Merge/PR to `master` (and branch deletion) only after explicit human approval
  (Definition of Done: human approval before merge).

## Decisions (locked in the spec, 2026-12-16 — do not re-open while implementing)

- Supported: pwsh >= 7.6 via `#Requires -Version 7.6`, on .NET 10 (pwsh 7.6 LTS) or
  .NET 11.0.1+ (pwsh 7.7.1+). Rejected: exactly .NET 11.0.0 (pwsh 7.7.0) — clean
  startup error, exit 1, no stack trace.
- The check lives in `functions/Test-SupportedRuntime.ps1` with an optional
  `-FrameworkDescription` parameter for unit tests; `FillPdf.ps1` throws when it returns
  `$false`.
- In-process execution (ADR 0006) is unchanged; no `DOTNET_*` workaround knobs.
- English canonical; German variants under `READMEs/` / `docs/de/`.
