# Analysis 2026-11-27: `SetValue` NullReferenceException after first run (BACKLOG „Technisches", P0)

## Status

Resolved for FillPDF — supported runtime pinned to PowerShell 7.6 LTS (.NET 10) on 2026-11-29 (ADR 0006); verified with pwsh 7.6.10, including repeated `Invoke-Pester ./test/` runs in one session.

The root cause is an upstream interaction between iText 9.8.1.1 and the .NET 11 JIT, not a defect in FillPDF's field-writing logic. The .NET 11 runtime does not occur on the pinned runtime (.NET 10 works, see upstream dotnet/runtime #137974), so no in-process workaround is needed. The temporary process isolation from ADR 0004 was removed again on 2026-11-29 because it did not protect in-process callers (the Pester suite) and forced object-parameter serialization.

The underlying upstream issue on .NET 11 remains unresolved. Draft reports for iText and dotnet/runtime exist but have not been submitted; the runtime fix is tracked upstream (dotnet/runtime #133826, backport #137392). FillPDF must not be run on .NET 11 (pwsh 7.7) until a fixed 11.0.x servicing runtime is confirmed.

## Problem

BACKLOG entry (`docs/BACKLOG.md`, „Technisches"): after running `FillPdf.ps1` successfully
once (or several times) in a pwsh session, every subsequent run fails with:

```
Error: Exception calling "SetValue" with "1" argument(s): "Object reference not set to an instance of an object."
```

The failure occurs „manchmal" (sometimes): the point at which a session flips from
healthy to failing varies. Once a session has flipped, every further run in that
process fails. A fresh pwsh process initially works again.

## Reproduction

Confirmed by replaying the BACKLOG steps exactly (pwsh 7.7.0 in the repo root,
`Import-Module ImportExcel`, Notenzeugnis XLSX command with `-NoFlatten`):

| Session | Observation |
| --- | --- |
| Interactive session, 3 consecutive runs | run 1: 25 PDFs OK; run 2: 25 PDFs OK; run 3: fails on the **first** `SetValue` of row 1 |
| User's session (evidence in `out\`, 18:51) | only `test_Notenzeugnis_filled_1.pdf` written — failed around row 2 |
| Fresh session, 6 consecutive runs (control experiment) | no flip at all (≈150 rows) |
| Fresh session, `DOTNET_TieredPGO=0`, 6 runs | flipped at run 6 |

Additional reproduction findings:

- Once flipped, **any** iText layout work in that process fails with the same
  `NullReferenceException`: filling any template (verified with `test.pdf`, `Textfeld 1`),
  and even drawing a plain `Paragraph` on a `Canvas` of a blank document. The whole
  iText.Layout engine is poisoned process-wide.
- Font work keeps functioning after the flip: `PdfFontFactory.CreateFont('Helvetica')`
  and `PdfFont.GetWidth(...)` still succeed.
- The session survives `FillPdf.ps1`'s `exit 1` (invoked with `&`), which is why the
  failing command can simply be re-run in the same shell.

## Root cause (verified)

The error is **not** in FillPDF's code and **not** in the data. It is a miscompilation
interaction between the iText 9.8.1.1 .NET port and the .NET 11 runtime that ships
with pwsh 7.7 (coreclr/mscordac 11.0.26.53018):

1. **Call site.** `functions/Set-PdfFormFields.ps1` calls `$field.SetValue($value)`.
   iText regenerates the field appearance through its layout engine. The full managed
   stack of the wrapped `NullReferenceException`:

   ```
   at iText.Layout.Renderer.LineRenderer.Layout(LayoutContext layoutContext)
   at iText.Layout.Renderer.ParagraphRenderer.DirectLayout(...)
   at iText.Layout.Renderer.ParagraphRenderer.Layout(...)
   at iText.Layout.Renderer.BlockRenderer.Layout(...)
   at iText.Forms.Form.Renderer.AbstractFormFieldRenderer.Layout(...)
   at iText.Layout.Renderer.RootRenderer.LayoutChild(...)
   at iText.Layout.Renderer.RootRenderer.AddChild(...)
   at iText.Layout.Renderer.CanvasRenderer.AddChild(...)
   at iText.Forms.Fields.PdfFormAnnotation.DrawTextFormFieldAndSaveAppearance()
   at iText.Forms.Fields.PdfFormAnnotation.RegenerateWidget()
   at iText.Forms.Fields.PdfFormField.RegenerateField()
   at iText.Forms.Fields.PdfFormField.SetFieldValue(String value, Boolean generateAppearance)
   at iText.Forms.Fields.PdfFormField.SetValue(String value)
   ```

2. **Latent fragile pattern in iText.** Decompiled from the vendored
   `lib/itext.9.8.1.1/lib/netstandard2.0/itext.layout.dll`, `LineRenderer.Layout` contains
   (executed on **every** line layout):

   ```csharp
   if (RenderingMode.HTML_MODE.Equals(GetProperty<RenderingMode?>(123)) && HasChildRendererInHtmlMode())
   ```

   `123` = `Property.RENDERING_MODE`. `AbstractRenderer.GetProperty<T1>(int)` walks
   own properties → model element → parent chain → `GetDefaultProperty` and has **no
   default** for `RENDERING_MODE`, so in normal (non-HTML) usage it returns an **unset
   (null) `RenderingMode?` every time**. The Java original is null-safe
   (`RenderingMode.HTML_MODE.equals(...)` returns `false` for null); the C# port passes a
   boxed null-`Nullable` to `Enum.Equals(object)`.

3. **JIT miscompilation.** With cdb attached to a flipped session, the first-chance
   access violation shows the faulting instruction `cmp dword ptr [rcx+8],1` with
   `rcx = 0`: the optimized JIT code takes the `hasValue == false` path, boxes the null
   `Nullable` to `null`, and then reads the enum value through the null box **without a
   null guard** — turning a clean `false` into a `NullReferenceException`. Identities
   verified via `TypeHandle.Value` matching: faulting `this` = `LineRenderer`,
   property `123` = `RENDERING_MODE`, boxed enum type = `RenderingMode` (compared
   against `HTML_MODE`, the literal `1` in the disassembly).

4. **Why „manchmal".** With default settings, the faulty optimized body is installed
   only when tiered compilation promotes the hot method chain in the background — a
   load- and timing-dependent event (the flip even happened *between* two probes with
   no iText activity in one session). Until that promotion, the same C# evaluates
   cleanly to `false`. After promotion, the faulty code stays installed for the life of
   the process → every subsequent layout fails → „jede weitere Ausführung des Befehls
   führt zu diesem Fehler".

**Controlled evidence (fresh pwsh processes, 6 × FillPdf run + layout health check each):**

| Configuration | Result |
| --- | --- |
| defaults | no flip in 6 runs — but the original interactive session flipped at run 3 → flip is nondeterministic |
| `DOTNET_TieredCompilation=0` | **broken at the baseline check, before any fill** — fully-optimized codegen faults from the first call |
| `DOTNET_TieredPGO=0` | flipped at run 6 — dynamic PGO is not required for the fault |

## Hypotheses investigated and eliminated

Do not re-investigate these; each was tested directly:

- **iText static state corruption** — deep before/after dumps of all static fields of
  all `itext*` assemblies (recursive, depth 3, collections, cycle-guarded) of a flipped
  vs healthy session are identical except expected growth (FontCache entries, usage
  counters). No field went null.
- **Assembly duplication / type identity split** — identical 113-assembly inventories,
  no duplicates by simple name (ImportExcel's EPPlus 4.5.3.2 present in both).
- **FontCache / font metrics corruption** — cached Type1Font entries and their metrics
  healthy after the flip; font creation and width measurement still work.
- **Finalizers / GC timing** — `[GC]::WaitForPendingFinalizers()` returns promptly in a
  flipped session; a first-chance NRE spy (compiled C#, works on any thread) logged zero
  background NREs; one workload + 40 forced GC cycles did not flip a fresh session.
- **ImportExcel / EPPlus interference** — loaded identically in healthy sessions.
- **Template- or data-specific trigger** — the flip hits any template and any field;
  the same input succeeds dozens of times before the flip.

## Practical consequences

- A flipped session never recovers. **Workaround until fixed: run each batch in a fresh
  pwsh process** (e.g. `pwsh -File .\FillPdf.ps1 ...` per run, or close and reopen the
  shell between runs).
- Do **not** use `DOTNET_TieredCompilation=0` as a workaround — the experiment shows it
  makes the failure immediate.
- `functions/Set-PdfFormFields.ps1` needs no change; the pattern lives inside iText.

## Fix candidates (undecided)

1. **Upstream iText**: report the fragile port pattern
   (`Enum.Equals(object)` with a boxed null-`Nullable`; the null-safe spelling would be
   `GetProperty<RenderingMode?>(...) == RenderingMode.HTML_MODE`). Any fix depends on
   iText shipping a release.
2. **Upstream dotnet/runtime**: report the missing null-box guard in the inlined
   `Enum.Equals` (miscompilation). Also release-dependent.
3. **FillPDF-side**: isolate each run in its own pwsh process so a flipped process
   never matters (also bounds memory/leaks). Local, fully under our control.
4. Combination: workaround (3) now, upstream reports (1)/(2) in parallel.

The remaining open detail of the mechanism: which exact tiering stage installs the
faulty body was not pinned down (plain tier-1 inlining vs a later reoptimization); the
experiments show only that it is installed asynchronously and nondeterministically.

## Environment and versions

- pwsh 7.7.0 (Microsoft Store package) → bundled .NET runtime 11.0.26.53018
  (`coreclr.dll`, `mscordaccore_amd64_amd64_11.0.26.53018.dll`)
- iText 9.8.1.1 (`netstandard2.0` assets, vendored in `lib/`, see ADR 0001)
- ImportExcel 7.8.10 (EPPlus 4.5.3.2)
- Windhawk (`windhawk.dll`) is injected into every pwsh process on this machine; it is
  present in healthy and flipped sessions alike and appears unrelated.

## Appendix: investigation artifacts

All probe scripts, dumps, decompilations and logs are kept alongside this document
in `docs/analyses/ERROR_setvalue-nre/fillpdf-probe\`:

- `probe1..14.ps1` + outputs — session poisoning tests, static/font caches, IL/TypeHandle
  identification, first-chance NRE spy, flip-timing experiments
- `experiment.ps1` — the tiering experiments above (the generated outputs `out-control\`
  and `out-pgo0\` were pruned afterwards; rerun the script to regenerate them)
- `src\*.java` — iText 9.8.1 Java sources (github.com/itext/itext-java, tag `9.8.1`)
  for cross-checking the port
- `decomp-LineRenderer.cs`, `decomp-AbstractRenderer.cs` — ilspycmd 9.1.0.7988
  decompilations of the vendored DLLs

Tools installed on this machine during the diagnosis (user scope, can be removed with
`dotnet tool uninstall --global <id>`): `dotnet-sos` 10.0.750501 (its SOS could not
attach to the Store runtime's .NET 11 DAC — unused in the end) and `ilspycmd` 9.1.0.7988.
cdb.exe (Windows SDK Debuggers) was already installed and was used with a manual
first-chance break plus register/disassembly analysis.

Reproducible flip check (run in a suspect session; `FAIL` = poisoned):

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

## Resolution (2026-11-27, updated 2026-11-29)

Candidate 3 (FillPDF-side process isolation, ADR 0004) was implemented on
2026-11-27 and **removed again on 2026-11-29**: it did not protect in-process
callers such as the Pester suite (repeated `Invoke-Pester ./test/` in one
pwsh 7.7 session still failed on the third run), and it forced serialization of
all object parameters. The supported runtime is now pinned to PowerShell 7.6 LTS
(.NET 10), where the miscompilation does not occur — recorded as ADR 0006
(`docs/adr/0006-pin-supported-runtime-to-pwsh-7-6-lts.md`). `FillPdf.ps1`
declares `#Requires -Version 7.6` and runs in-process.

The upstream reports for iText (candidate 1) and dotnet/runtime (candidate 2)
are drafted next to this document
(`2026-11-27-setvalue-nre-upstream-itext.md`,
`2026-11-27-setvalue-nre-upstream-dotnet.md`) and have **not** been submitted.
The runtime pin can be relaxed once a fixed .NET 11 servicing runtime
(dotnet/runtime #137392) or a null-safe iText release is confirmed.

**Update 2026-12-16:** that condition is now met and verified. The fix
(dotnet/runtime #137392, merged into `release/11.0` on 2026-11-13, servicing-approved)
shipped in **.NET 11.0.1** (2026-12-08 wave), which pwsh **7.7.1** bundles (coreclr
11.0.126.57004). The verification experiment
(`2026-12-15-pwsh-771-net1101-verification.md`, same directory) ran GREEN on exactly that
runtime: zero NREs across 60 deterministic trigger probes (incl.
`DOTNET_TieredCompilation=0`, which failed at the first layout call on 11.0.0), 30
read-back-verified in-process fills, 9 XLSX runs and 9 consecutive in-process
`Invoke-Pester` passes (191/191 each) across 3 fresh processes. ADR 0012 therefore relaxes
the pin: pwsh 7.6 LTS (.NET 10) **and** pwsh 7.7.1+ (.NET 11.0.1+) are supported, while
exactly .NET 11.0.0 (pwsh 7.7.0) is rejected at startup by `Test-SupportedRuntime`
(`FillPdf.ps1`). In-process execution (ADR 0006) is unchanged.

