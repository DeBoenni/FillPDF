# ADR 0006: Pin the supported runtime to PowerShell 7.6 LTS (.NET 10)

## Status

Superseded in part — 2026-12-16 by [ADR 0012](0012-support-pwsh-771-net1101-plus.md):
the supported runtime is now **pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+ (.NET 11.0.1+)**,
with exactly .NET 11.0.0 (pwsh 7.7.0) rejected at startup. Verified by the 2026-12-15
experiment (`docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md`,
GREEN). The in-process execution decision of this ADR stands unchanged. This ADR remains
as the historical record of the pin and its rationale.

## Context

- The `SetValue` NullReferenceException investigated in
  `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md` is a .NET 11 JIT
  miscompilation (inlined `Enum.Equals(object)` dereferences a boxed null `Nullable`),
  triggered by iText 9.8.1.1's `LineRenderer.Layout`. Upstream reports confirm the same
  code works on .NET 10 (dotnet/runtime #137974); the runtime fix is in main (#133826)
  with a `release/11.0` backport (#137392) pending a servicing release.
- ADR 0004 isolated each run in a child pwsh process as a temporary mitigation. This
  worked for the entry point but not for in-process callers: `Invoke-Pester ./test/`
  dot-sources `functions/Set-PdfFormFields.ps1` and calls iText directly in the test
  process, so the third run in one pwsh 7.7 session failed. The isolation also forced
  serialization of all object parameters (`ConvertTo-JsonArgument`, `FILLPDF_JSON_*`
  spill files), which is unwanted complexity.
- On pwsh 7.6.10 (.NET 10) the whole suite — including repeated `Invoke-Pester ./test/`
  runs in one session and the smoke harness — passes without any isolation, confirmed
  by the user on 2026-11-29.

## Decision

- The supported and tested runtime is **PowerShell 7.6 LTS** (.NET 10). `FillPdf.ps1`
  and the test suite declare `#Requires -Version 7.6`.
- The ADR 0004 process isolation and all parameter serialization
  (`functions/ConvertTo-JsonArgument.ps1`, the `FILLPDF_ISOLATED` guard, the
  `FILLPDF_JSON_*` spill mechanism) are removed; `FillPdf.ps1` executes in-process and
  object parameters (`-Data`/`-Mapping`/`-Variables`) are passed as live objects.
- Do not run FillPDF on .NET 11 (pwsh 7.7) until a fixed 11.0.x servicing runtime is
  available; the upstream iText/dotnet reports remain drafted in the analysis folder.

## Consequences

- Positive: no child process, no parameter serialization, no environment-variable
  contracts; object inputs keep their .NET types end-to-end (e.g. `DateTime` with
  per-field `dateFormat`); tests run the real code path in-process.
- Positive: repeated runs in one session are safe on the pinned runtime.
- Negative: callers on pwsh 7.7 / .NET 11 are unsupported; the `#Requires` guard only
  enforces a minimum version, so a runtime check remains a possible hardening step.
- Revisit when the .NET 11 servicing fix (#137392) ships or iText respells the
  comparison: the runtime pin can then be relaxed to the then-current LTS.

## Alternatives considered

- Keep ADR 0004 isolation — rejected: does not protect in-process callers (Pester), and
  adds serialization complexity (see Context).
- Upgrade/downgrade iText — rejected: 9.8.1.1 is the latest release and 9.8.0 / 9.7.0 /
  9.3.0 / 8.0.5 fail identically; the fault is in the runtime JIT, not the library
  version.
- `DOTNET_JitMinOpts=1` or other JIT knobs — rejected: `DOTNET_TieredCompilation=0` makes
  the failure immediate; min-opts deoptimizes the whole process and is only a fallback.
