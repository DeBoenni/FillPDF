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
- [ ] Task 3 — RED: `test/Test-SupportedRuntime.Tests.ps1` written first, fails
      (function does not exist yet).
- [ ] Task 4 — GREEN: `functions/Test-SupportedRuntime.ps1` + guard in `FillPdf.ps1`
      (after the function library is loaded, before iText) + `.NOTES` update in
      `FillPdf.ps1`.
- [ ] Task 5 — ADR 0012 (new) + ADR 0006 status superseded-in-part.
- [ ] Task 6 — curated graph: node/edge for ADR 0012 in `build_pipeline_graph.py`,
      rebuild (`graphifyy` 0.9.55, run twice, byte-identical `graph.json`),
      regenerate `sources.sha256`; `test/GraphDrift.Tests.ps1` + `tools/Check-GraphDrift.ps1`
      green; full Pester suite (pinned 5.7.1, fresh process) + smoke harness green on
      pwsh 7.7.1.
- [ ] Task 7 — user docs + knowledge layer: `README.md`, `READMEs/README.de.md`,
      `docs/testing.md`, `docs/de/testing.md`, `.vibe/references/testing-patterns.md`,
      `AGENTS.md` (supported-runtime + testing bullets), Resolution note in
      `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`, BACKLOG completed
      entries (EN `docs/BACKLOG.md`, DE `docs/de/BACKLOG.md`), follow-up note in the
      experiment file.
- [ ] Task 8 — commit Tasks 3–7 on this branch; present evidence + diff.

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
