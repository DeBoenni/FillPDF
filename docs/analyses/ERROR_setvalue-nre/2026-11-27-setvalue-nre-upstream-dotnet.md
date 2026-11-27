# Upstream report draft — dotnet/runtime

> **Draft — not submitted.** Prepared 2026-11-27 as part of the FillPDF
> investigation. Review before posting. Full analysis:
> `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md` (same directory).
> Target repository: `github.com/dotnet/runtime`.

---

**Title:** JIT (11.0.26): inlined `Enum.Equals(object)` / `Unbox` dereferences a null box from an unset `Nullable<T>` → `NullReferenceException`

## Summary

On .NET 11.0.26 (x64, Windows, runtime bundled with PowerShell 7.7.0), an
`enumValue.Equals((object)nullableWithoutValue)` call — where the argument is a
boxed null-`Nullable<T>` — works as documented (returns `false`) in the
tier-0/tier-1 code paths, but after tiered JIT installs the optimized body of
the calling method, the same call throws `NullReferenceException`. The
optimized code appears to omit the null-box guard: with cdb attached to an
affected process, the first-chance access violation shows the faulting
instruction `cmp dword ptr [rcx+8],1` with `rcx = 0` — the enum value is read
through the null box. The faulty body is installed asynchronously and
nondeterministically, and then persists for the life of the process.

## Environment

| Component | Version |
| --- | --- |
| Runtime | .NET 11.0.26.53018 (`coreclr.dll`, `mscordaccore_amd64_amd64_11.0.26.53018.dll`), bundled with pwsh 7.7.0 (Microsoft Store build) |
| OS | Windows 11 x64 |
| Caller | iText 9.8.1.1, `netstandard2.0` assets, loaded into PowerShell |

## The user code involved

iText 9.8.1.1's `LineRenderer.Layout` (decompiled):

```csharp
if (RenderingMode.HTML_MODE.Equals(GetProperty<RenderingMode?>(Property.RENDERING_MODE)) ...)
```

`GetProperty<RenderingMode?>` returns an unset `Nullable<RenderingMode>`
(null boxed value) in this scenario, so `Enum.Equals(object)` receives a null
box. `System.Enum.Equals(object)` is documented to return `false` for `null`;
the pre-optimization code paths do.

First-chance exception stacks (PowerShell-hosted, affected process) point at
`System.Runtime.CompilerServices.CastHelpers.Unbox(MethodTable* toTypeHnd, Object obj)`
with `obj == null`, called from the generic `GetProperty<T1>` chain:

```
NRE at System.Runtime.CompilerServices.CastHelpers.Unbox(MethodTable* toTypeHnd, Object obj)
   at iText.Layout.ElementPropertyContainer`1.GetOwnProperty[T1](Int32 property)
   at iText.Layout.ElementPropertyContainer`1.GetProperty[T1](Int32 property)
   at iText.Layout.Element.AbstractElement`1.GetProperty[T1](Int32 property)
   at iText.Layout.Renderer.AbstractRenderer.GetProperty[T1](Int32 key)
```

With cdb (first-chance break on the AV) the faulting instruction is
`cmp dword ptr [rcx+8],1` with `rcx = 0`; identities were verified via
`TypeHandle.Value` matching: faulting `this` = `LineRenderer`, property id
`123` = `RENDERING_MODE`, boxed enum type = `RenderingMode`, compare literal
`1` = `HTML_MODE`.

## Tiering behavior (controlled experiments, fresh processes)

| Configuration | Result |
| --- | --- |
| defaults | unaffected in 6 control runs, but the original interactive session flipped at its 3rd fill run — the flip is load/timing dependent |
| `DOTNET_TieredCompilation=0` | **broken at the baseline check, before any fill** — the fully-optimized-from-the-start codegen faults from the first call |
| `DOTNET_TieredPGO=0` | flipped at run 6 — dynamic PGO is **not** required for the fault |

The `DOTNET_TieredCompilation=0` result also rules out that this is a
tier-0/tier-1 bug: only the fully-optimized path miscompiles.

## Reproduction status — please read before asking for a minimal repro

- The bug is **only** observed on the .NET 11 runtime shipped inside the
  pwsh 7.7.0 Store package. This machine has only the .NET 9 SDK (9.0.321)
  installed, so **no standalone C# repro is included**: we cannot build a
  net11.0 app here. We expect a net9.0 console app with
  `rollForward: LatestMajor` running on the .NET 11 runtime to be the minimal
  repro path (`enumValue.Equals((object)new RenderingMode?())` in a hot loop
  that tiering promotes) but have not been able to test it.
- Plain PowerShell-level micro-loops calling `Enum.Equals` directly do **not**
  reproduce the fault (the DLR binds the call as a plain `callvirt` that is not
  optimized the same way). The reliable repro needs the iText layout workload:
  load iText 9.8.1.1 into pwsh, then in **one process** run a 25-row AcroForm
  fill batch repeatedly (2-6 runs) and check layout health after each run:

```powershell
try {
    $d = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfWriter]::new("$env:TEMP\flipcheck.pdf"))
    $pc = [iText.Kernel.Pdf.Canvas.PdfCanvas]::new($d.AddNewPage())
    $cv = [iText.Layout.Canvas]::new($pc, [iText.Kernel.Geom.Rectangle]::new(36, 700, 300, 800))
    [void]$cv.Add([iText.Layout.Element.Paragraph]::new('flip check'))
    $d.Close()
    'HEALTHY'
} catch { 'FAIL: ' + $_.Exception.InnerException.GetType().Name }
```

- Evidence available on request: cdb first-chance analysis (registers +
  disassembly), first-chance NRE stacks, deep static-field dumps of affected
  vs healthy processes (iText static state ruled out), assembly inventories,
  decompilations of the caller chain, and the tiering experiment logs.

## Questions

1. Is this a known regression in the inlining of `Enum.Equals(object)` /
   `CastHelpers.Unbox` on .NET 11 (x64)?
2. What further capture would help triage without an SDK here (e.g. SuperPMI
   replay, `DOTNET_JitDisasm` output from the pwsh-hosted process)? We can run
   pwsh with arbitrary `DOTNET_*` environment variables and cdb, but cannot
   compile .NET 11 binaries on this machine.
3. Should `Nullable<T>`→object boxing sites like this be expected to rely on
   the null-box guard in `Enum.Equals` at all, or is there guidance to treat
   `Enum.Equals(object)` with possibly-null arguments as unsupported?

## Impact

Once the faulty body is installed, every subsequent layout operation in the
process throws; for iText users on this runtime this presents as a permanent,
nondeterministic "works once, then always fails" failure. Workaround in our
project: run each unit of work in a fresh process.
