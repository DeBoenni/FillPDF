# ADR 0004: Isolate each FillPDF run in a child pwsh process

## Status

Superseded — 2026-11-29 by [ADR 0006](0006-pin-supported-runtime-to-pwsh-7-6-lts.md).
The isolation is removed again: the supported runtime is pinned to PowerShell 7.6 LTS
(.NET 10), where the .NET 11 JIT miscompilation does not occur (verified with pwsh 7.6.10,
including repeated `Invoke-Pester ./test/` runs in one session). This ADR remains as the
historical record of the investigation and of the temporary mitigation.

## Context

- The backlog reported that a second execution of `FillPdf.ps1` inside the same
  interactive pwsh session fails with
  `Error: Exception calling "SetValue" with "1" argument(s): "Object reference not set to an instance of an object."`
  and every subsequent run fails the same way, while a fresh session works again.
- The investigation (see
  `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md`) traced this to a
  runtime bug, not a FillPDF defect: iText 9.8.1.1's .NET port calls
  `RenderingMode.HTML_MODE.Equals(GetProperty<RenderingMode?>(Property.RENDERING_MODE))`
  in `LineRenderer.Layout`, where `GetProperty<RenderingMode?>` returns a boxed
  null-`Nullable`. The .NET 11 runtime (11.0.26, bundled with pwsh 7.7.0) installs an
  optimized, inlined `Enum.Equals` body without a null-box guard once tiered JIT
  kicks in — the first `cmp` then dereferences a null reference. The faulty body is
  installed asynchronously and nondeterministically, which matches the observed
  "sometimes after the first run" behavior; once flipped, the process stays broken.
- Consequence of that mechanism: **any** in-process reuse of iText layout code in a
  long-lived pwsh process is unreliable on this runtime. FillPDF is invoked from
  interactive sessions and scripts precisely in that way (`.\FillPdf.ps1 ...`,
  `& $path ...`), so the failure is reachable in normal use.
- The bug is not in FillPDF's own code (`Set-PdfFormFields` etc. are correct), so a
  FillPDF-side "fix" can only change the execution environment of a run.

## Decision

- `FillPdf.ps1` self-isolates: unless the environment variable `FILLPDF_ISOLATED`
  is set to `1`, the script relaunches itself once in a child pwsh process
  (via `[Environment]::ProcessPath`), forwards all bound parameters to the child,
  waits for it, and exits the parent with the child's exit code.
- The child sees `FILLPDF_ISOLATED=1` and performs the actual work in-process. The
  recursion guard prevents an infinite relaunch chain. `FillPdf.ps1` sets the
  variable only around the child call and restores the previous value
  (or removes it) afterwards, so the caller's environment is not polluted.
- Parameter forwarding covers bound parameters of all kinds: strings and paths as
  `-Name value`, switches as `-Name` or `-Name:$false` (both `[switch]` script
  parameters and common parameters such as `-Verbose`, which bind as
  `SwitchParameter`), and booleans as `-Name` / `-Name:$false`. Unbound parameters
  are not forwarded; the child uses its own defaults.
- Isolation is always on; there is no opt-in or opt-out CLI parameter. The only
  bypass is the documented environment variable, which exists for the guard itself
  and for callers who knowingly accept the risk. If `[Environment]::ProcessPath`
  is empty, the script falls back to running in-process with a verbose notice.
- Output, console behavior and exit codes are unchanged: stdout/stderr of the child
  stream directly through the parent, and the parent propagates the child's exit
  code. One side effect is now deterministic: the parent always exits with the
  child's code, even on success (previously an in-process success run left
  `$LASTEXITCODE` at whatever a previous native command had set).
- The workaround stays until an upstream fix (iText release with a null-safe
  comparison, or a runtime fix for the inlined `Enum.Equals`) is confirmed on this
  project's supported runtimes; removing the guard later is a small, isolated change.

## Consequences

- Positive: a flipped JIT no longer matters — every run starts from a fresh process,
  so the reported failure mode is gone for interactive and scripted callers alike,
  regardless of how often a session invokes FillPDF.
- Positive: per-run process boundaries also bound any iText memory growth and leaks
  to a single run, and they make runs independent of whatever else a session did
  to shared static state before.
- Positive: the change is invisible to callers — same command line, same output,
  same exit codes — and the guard is one self-contained block at the top of the
  entry point.
- Negative: each run pays one extra pwsh startup (~0.3–0.5 s) for the parent
  wrapper, and `-File`-style callers see a double hop (their child relaunches a
  grandchild). For the workload FillPDF targets (one template, up to dozens of
  rows per invocation) this is acceptable.
- Negative: in-process dot-sourcing or `& $path` callers now end with `exit`, which
  terminates the *script*, not the caller's session (verified), but callers who
  relied on statements after the call in exotic edge cases (e.g. relying on a stale
  `$LASTEXITCODE`) will see the new, deterministic behavior instead.
- Negative: the environment-variable bypass is a documented contract; if callers set
  `FILLPDF_ISOLATED=1` themselves, they opt into the pre-fix risk and there is no
  second safety net.
- Security: the guard constructs only fixed argument names plus values the caller
  already passed to the script; it passes them as an argument array to the known
  pwsh binary (`[Environment]::ProcessPath`), never through a shell or
  `Invoke-Expression`. Untrusted inputs (paths, data, mappings) keep flowing through
  the same parameter binding as before.
- The tiering experiments in the analysis show `DOTNET_TieredCompilation=0` makes
  the failure immediate — no environment-variable-based workaround is viable, and
  none is shipped.
- Tests: `test/FillPdf.Tests.ps1` covers the relaunch (verbose marker plus filled
  output), switch/-Verbose forwarding, the `FILLPDF_ISOLATED=1` bypass, exit-code and
  stderr propagation on failure, and environment restoration. The smoke harness
  (`test/test_FillPDF.ps1`) guards overall behavior including the double hop.

## Alternatives considered

- Document-only convention ("always run in a fresh pwsh") — rejected: it does not
  change behavior, is easy to violate accidentally (`.\FillPdf.ps1` from an
  interactive session is the documented usage), and leaves a known data-loss-grade
  failure mode in place.
- A separate wrapper script (`Run-FillPdf.ps1`) that callers invoke instead —
  rejected: every existing invocation of `FillPdf.ps1` would still carry the bug;
  the entry point itself must be safe to call.
- Set `DOTNET_TieredCompilation=0` (or another tiering/PGO knob) for the run —
  rejected: the experiment in the analysis shows this preset makes the failure occur
  from the very first call; it worsens the problem instead of containing it.
- Retry-on-NRE inside `FillPdf.ps1` — rejected: a flipped process stays flipped, so
  in-process retries cannot succeed; only a process boundary helps.
- Wait for upstream fixes (iText null-safe comparison; runtime `Enum.Equals`
  guard) without a local change — rejected as the sole measure: both are
  outside this project's control and release timing is unknown; upstream drafts
  are tracked alongside the analysis, but FillPDF needed a working answer now.
