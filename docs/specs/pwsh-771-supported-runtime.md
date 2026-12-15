# Spec: Supported runtime — pwsh 7.6 LTS and pwsh 7.7.1+ (.NET 11.0.1+); reject .NET 11.0.0 exactly

Status: Accepted — 2026-12-16 (approved by the human in the session that ran and
committed the verification experiment; decision to be recorded as ADR 0012; plan:
`docs/plans/pwsh-771-supported-runtime/plan.md`; experiment evidence:
`docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md`,
committed as `85be0a7` on `feature/pwsh-771-supported-runtime`).

## Objective

ADR 0006 pinned the supported runtime to PowerShell 7.6 LTS (.NET 10) because pwsh 7.7.0
(.NET 11.0.0, coreclr 11.0.26.53018) miscompiles iText 9.8.1.1's inlined
`Enum.Equals(object)` (dotnet/runtime #133817), so repeated in-process `SetValue`/layout
work flips to a process-wide `NullReferenceException`. The 2026-12-15 experiment proved
empirically that pwsh **7.7.1 / .NET 11.0.1** (coreclr 11.0.126.57004, containing the
servicing fix #137392) never flips: 60/60 deterministic trigger probes, 30 read-back-verified
in-process CSV fills, 9 XLSX runs (incl. 25-row workbooks) and 9 consecutive in-process
`Invoke-Pester` passes (191/191 each) across 3 fresh processes, zero NREs.

This spec relaxes the pin accordingly: **support pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+
(.NET 11.0.1+); reject exactly .NET 11.0.0 (pwsh 7.7.0) at startup with a clean error.**
In-process execution (ADR 0006's main decision) is unchanged.

## Design

- `#Requires -Version 7.6` in `FillPdf.ps1` stays as the minimum-version guard.
- New `functions/Test-SupportedRuntime.ps1` (`Test-SupportedRuntime`): returns `$false` only
  when the .NET framework description is exactly `.NET 11.0.0` (the broken runtime). Takes an
  optional `-FrameworkDescription` (defaults to the live
  `[RuntimeInformation]::FrameworkDescription`) so the rule is unit-testable.
- `FillPdf.ps1` calls `Test-SupportedRuntime` right after loading the function library and
  throws a clean error (exit 1, message only, no stack trace) naming the detected runtime and
  the supported ones — before any iText work happens.
- Documentation: new ADR 0012; ADR 0006 status updated (superseded in part — the pin
  relaxes, in-process execution stands); supported-runtime sections in `AGENTS.md`,
  `README.md`, `READMEs/README.de.md`, `docs/testing.md`, `docs/de/testing.md`,
  `.vibe/references/testing-patterns.md`; Resolution note in
  `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`; BACKLOG completed entries
  (EN/DE); curated graph node/edge + `sources.sha256` rebuild
  (`docs/graphs/fillpdf-pipeline/`).

## Success criteria

- [ ] `test/Test-SupportedRuntime.Tests.ps1`: `.NET 11.0.0` → `$false`; `.NET 10.x`,
       `.NET 11.0.1`, `.NET 12.x` → `$true`; the live runtime of the test process → `$true`.
- [ ] `FillPdf.ps1` wiring: on a rejected runtime it exits 1 with the clean
       "unsupported runtime" message before writing anything (reviewed; simulated via the
       function parameter, since the test machine runs a supported runtime).
- [ ] No behavior change on supported runtimes: full Pester suite (pinned 5.7.1, fresh
       process) and `pwsh -File test/test_FillPDF.ps1` green on pwsh 7.7.1.
- [ ] Graph drift green: `test/GraphDrift.Tests.ps1` passes; graph rebuilt deterministically
       (`build_pipeline_graph.py` run twice, byte-identical `graph.json`);
       `tools/Check-GraphDrift.ps1` clean.
- [ ] User docs (EN/DE), `AGENTS.md`, analysis Resolution note and BACKLOG entries are
       consistent with ADR 0012.

## Constraints

- Clean error messages only — no stack traces, no row data (security checklist).
- No new runtime knobs (`DOTNET_*` variables stay undocumented as workarounds — the 2026-11-27
  analysis showed `DOTNET_TieredCompilation=0` makes 11.0.0 fail immediately, and on 11.0.1 no
  knob is needed).
- English is canonical; German variants under `READMEs/` and `docs/de/` carry the same
  content with their language-switcher headers untouched.

## Decisions locked (human, 2026-12-16)

1. Relax the pin to pwsh 7.6 LTS **and** pwsh 7.7.1+ (.NET 11.0.1+) — 7.6 LTS stays valid.
2. Include the hardening check that rejects .NET 11.0.0 exactly (ADR 0006's flagged option).
3. Follow-up work (spec/plan/ADR/code/docs) goes on the new branch
   `feature/pwsh-771-supported-runtime`; merging to `master` waits for explicit human
   approval.
