# ADR 0012: Support pwsh 7.7.1 (.NET 11.0.1+) alongside pwsh 7.6 LTS; reject .NET 11.0.0 exactly

## Status

Accepted — 2026-12-16 (spec `docs/specs/pwsh-771-supported-runtime.md`, Accepted 2026-12-16;
plan `docs/plans/pwsh-771-supported-runtime/plan.md`; supersedes the runtime pin of
ADR 0006 in part — see ADR 0006's status note).

## Context

- ADR 0006 pinned the supported runtime to PowerShell 7.6 LTS (.NET 10) because pwsh 7.7.0
  (.NET 11.0.0, coreclr 11.0.26.53018) miscompiles the inlined `Enum.Equals(object)` in
  iText 9.8.1.1's `LineRenderer.Layout` (dotnet/runtime #133817, regression from #122779),
  so repeated in-process `SetValue`/layout work flips to a process-wide
  `NullReferenceException` (analysis:
  `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`).
- The upstream fix (#133826 in main, backport #137392 into `release/11.0`,
  servicing-approved 2026-11-13) shipped in **.NET 11.0.1** (2026-12-08 servicing wave);
  pwsh **7.7.1** bundles .NET 11.0.1 (coreclr 11.0.126.57004). Upstream iText report #137382
  is closed as completed.
- The planned verification experiment
  (`docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md`)
  ran on pwsh 7.7.1 / .NET 11.0.1 and was **GREEN**: 3 fresh processes x 20 deterministic
  trigger probes (default / `DOTNET_TieredCompilation=0` / `DOTNET_TieredPGO=0`) all
  healthy — including `TieredCompilation=0`, which failed at the first layout call on
  11.0.0; 10/10 in-process CSV fills per process with read-back-verified field values;
  3/3 XLSX fixture runs plus 3/3 runs of a 25-row workbook per process; 3 consecutive
  in-process `Invoke-Pester` passes per process (191/191 each). Zero NREs anywhere.

## Decision

- **Supported runtime:** PowerShell 7.6 LTS (.NET 10) **and** pwsh 7.7.1+ (.NET 11.0.1+).
  `#Requires -Version 7.6` in `FillPdf.ps1` stays as the minimum-version guard.
- **Rejected:** exactly .NET 11.0.0 (pwsh 7.7.0). `functions/Test-SupportedRuntime.ps1`
  returns `$false` only for the framework description `.NET 11.0.0`; `FillPdf.ps1` calls it
  right after loading the function library (before any iText work) and throws a clean
  error (exit 1, message only, no stack trace, no row data).
- **In-process execution is unchanged** — the main decision of ADR 0006 stands;
  repeated in-process runs are verified safe on both supported runtime lines.
- Documentation updated in the same change: `AGENTS.md`, `README.md`,
  `READMEs/README.de.md`, `docs/testing.md`, `docs/de/testing.md`,
  `.vibe/references/testing-patterns.md`, the Resolution note in the 2026-11-27
  analysis, BACKLOG completed entries (EN/DE), and the curated graph
  (`docs/graphs/fillpdf-pipeline/`).

## Consequences

- Positive: users on pwsh 7.7.1+ (the current release line) can run FillPDF, including
  repeated in-process runs and the Pester suite in one session; the 2026-12-15
  experiment is the evidence.
- Positive: a user still on pwsh 7.7.0 gets an immediate, deterministic, clean error
  instead of a nondeterministic mid-run NRE that poisons the whole process.
- Negative: .NET 11.0.0 is rejected even though a fresh process "sometimes works" before
  the flip — the flip is load- and timing-dependent, so allowing it would keep the
  original failure mode reachable.
- Revisit when a future runtime line appears: `Test-SupportedRuntime` only blocks the
  exact broken description; anything newer is allowed by default (and covered by the
  test suite on each supported line).

## Alternatives considered

- Keep the pin to pwsh 7.6 LTS only — rejected: .NET 11.0.1 is verified fixed
  (experiment above), and 7.6 LTS stays valid alongside.
- Allow .NET 11.0.0 with a warning — rejected: the failure is nondeterministic and
  process-wide (breaks in-process callers such as the Pester suite); a loud rejection is
  strictly safer.
- JIT knobs (`DOTNET_TieredCompilation=0` etc.) as a workaround — rejected per the
  2026-11-27 analysis: on 11.0.0 `DOTNET_TieredCompilation=0` makes the failure
  *immediate*; on 11.0.1 no knob is needed.
