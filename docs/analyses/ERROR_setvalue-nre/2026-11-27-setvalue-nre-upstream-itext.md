# Upstream report draft — iText (itext-dotnet)

> **Draft — not submitted.** Prepared 2026-11-27 as part of the FillPDF
> investigation. Review before posting. Full analysis:
> `docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md` (same directory).
> Target repository: `github.com/itext/itext-dotnet`.

---

**Title:** `LineRenderer`: NullReferenceException from `Enum.Equals(object)` on unset `RenderingMode` (null `Nullable`) on .NET 11 — suggest the null-safe `==` spelling

## Summary

On .NET 11 (11.0.26, bundled with PowerShell 7.7.0), repeated layout work with
iText 9.8.1.1 (`netstandard2.0` assets) can start throwing
`NullReferenceException` from inside `LineRenderer.Layout` — for us this
surfaced as an NRE from `PdfFormField.SetValue(...)` when filling AcroForm
fields repeatedly in one process. The immediate cause is a **.NET runtime
miscompilation** (being reported separately to dotnet/runtime): the runtime
inlines `Enum.Equals(object)` and dereferences the argument box without a
null guard. We are filing this here as well because iText contains the fragile
spelling, and the same class already contains the null-safe spelling that is
immune to this runtime bug.

## Environment

| Component | Version |
| --- | --- |
| iText | 9.8.1.1 (`lib/netstandard2.0` assets) |
| Runtime | .NET 11.0.26.53018 (bundled with pwsh 7.7.0, Microsoft Store build) |
| Host | PowerShell 7.7.0, Windows 11 x64 |

## The problematic pattern

`LineRenderer.Layout` (decompiled, iText 9.8.1.1):

```csharp
if (RenderingMode.HTML_MODE.Equals(GetProperty<RenderingMode?>(Property.RENDERING_MODE))
    && HasChildRendererInHtmlMode())
```

`GetProperty<RenderingMode?>` walks own properties → model element → parent
chain → `GetDefaultProperty` and has **no default** for `RENDERING_MODE`. In
normal (non-HTML) usage it returns an **unset (null) `RenderingMode?` every
time** — so this call passes a boxed null-`Nullable` to `Enum.Equals(object)`
on every layout.

A second site in the same class has the same shape (decompiled line ~1088;
Java `LineRenderer.java` line 1178):

```csharp
if (RenderingMode.HTML_MODE.Equals(childRenderer.GetProperty<RenderingMode?>(Property.RENDERING_MODE)))
```

## What the runtime does with it (the bug being reported to dotnet/runtime)

`Enum.Equals(object)` is documented to return `false` when the argument is
`null`, and the tier-0/tier-1 code paths do exactly that. Once tiered JIT
installs the optimized body (asynchronously, nondeterministically — for us
typically after a few thousand layout calls), the inlined code omits the
null-box guard: with cdb attached to an affected process, the first-chance
access violation shows the faulting instruction `cmp dword ptr [rcx+8],1` with
`rcx = 0` — it reads the enum value through the null box. A clean `false`
becomes a `NullReferenceException`, and every subsequent layout in that
process fails.

We verified the identities via `TypeHandle.Value` matching: faulting `this` =
`LineRenderer`, property id `123` = `RENDERING_MODE`, boxed enum type =
`RenderingMode`, compared literal `1` = `HTML_MODE`.

## Suggested change

The same class already uses the null-safe lifted-`Nullable` comparison
elsewhere, e.g. (decompiled line ~1008, and line ~1991 for `SVG_MODE`):

```csharp
if (RenderingMode.HTML_MODE == GetProperty<RenderingMode?>(Property.RENDERING_MODE)
    && HasInlineBlocksWithVerticalAlignment())
```

`Nullable<T> == T` compiles to `HasValue && Value == T`, which handles the
unset case without boxing and cannot be miscompiled this way. Replacing the two
`HTML_MODE.Equals(...)` calls with the `==` form used by the neighboring code
would make iText immune to this runtime bug with identical semantics. (The
Java original uses `RenderingMode.HTML_MODE.equals(...)`, which is guaranteed
`false` for a `null` argument — the port's semantics are right; only the
spelling is not defensive on .NET.)

## Reproducing the runtime bug (for completeness)

PowerShell, one process, run repeatedly until the process "flips" (typically
run 2-6 of a 25-document fill batch; `FAIL` = affected):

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

Note: `DOTNET_TieredCompilation=0` makes the failure immediate instead of
avoiding it — this is a miscompilation of the fully-optimized code path, not
of tier-0/tier-1 code.

## Artifacts available on request

Decompilations (`LineRenderer`, `AbstractRenderer` via ilspycmd 9.1),
assembly inventories, static-field dumps of affected vs healthy processes,
cdb first-chance analysis, and the tiering experiment logs.
