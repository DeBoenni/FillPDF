# ADR 0013: Minimize `lib/` to the runtime-needed packages

## Status

Accepted — 2026-12-20

## Context

ADR 0001 vendored the full transitive NuGet closure of `itext 9.8.1.1` into `lib/` — 53 package
folders (38 unique package IDs). The goal now is a minimal runtime footprint: `lib/` holds what
FillPDF actually needs at runtime and nothing more. Removal had to be safe on **both** supported
runtime lines (ADR 0012): pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+ (.NET 11.0.1+).

Analysis (2026-12-20, probe scripts in the session scratchpad):

- `Import-iText` maps, per package folder, only the DLLs of the best loadable TFM folder.
  11 folders contain **no loadable DLL at all** (their `lib/<tfm>/` holds only `_._` placeholders):
  `Microsoft.NETCore.Platforms`/`Microsoft.NETCore.Targets` (both versions),
  `runtime.native.System.4.0.0`, `System.Collections` (both), `System.Globalization.4.3.0`,
  `System.Reflection.Primitives` (both), `System.Resources.ResourceManager` (both),
  `System.Runtime.Handles` (both), `System.Text.Encoding` (both), `System.Threading.Tasks` (both).
  They contribute nothing to the assembly map — dead weight.
- 15 folders are **older duplicate versions** of a package ID already vendored at a higher version
  (e.g. `System.Runtime.4.1.0` next to `System.Runtime.4.3.0`). NuGet unifies to the highest version,
  and the map keeps only one DLL per file name anyway.
- Of the remaining DLLs, 22 are **provided by the pwsh runtime itself on both supported lines**
  (the `System.*` contract facades such as `System.Runtime`/`System.IO`/`System.Reflection`/
  `System.Runtime.Loader`, `System.IO.Pipelines`, `System.Security.Cryptography.Pkcs`/`Xml` —
  shipped by pwsh via `Microsoft.Windows.Compatibility` —, `System.Text.Json`,
  `System.Text.Encodings.Web`, `System.Text.Encoding.CodePages`, and
  `Microsoft.Extensions.Primitives`). Verified against the actual pwsh 7.6.11 win-x64 package
  (`pwsh.deps.json` TPA list) plus the `Microsoft.NETCore.App.Ref` 10.0.16 pack, and against the
  local pwsh 7.7.1 install (`pwsh.deps.json`) plus the `Microsoft.NETCore.App.Ref` 11.0.1 pack.
  The default load context resolves these before the `AssemblyResolve` fallback ever fires, so the
  `lib/` copies were never loaded.

## Decision

`lib/` keeps exactly **10 package folders**:

- `itext.9.8.1.1`, `itext.commons.9.8.1.1`
- `Microsoft.DotNet.PlatformAbstractions.1.1.0`
- `Microsoft.Extensions.DependencyInjection.5.0.0`, `Microsoft.Extensions.DependencyInjection.Abstractions.5.0.0`
- `Microsoft.Extensions.DependencyModel.10.0.2`
- `Microsoft.Extensions.Logging.5.0.0`, `Microsoft.Extensions.Logging.Abstractions.5.0.0`
- `Microsoft.Extensions.Options.5.0.0`, `Microsoft.Extensions.Primitives.5.0.0`

The `Microsoft.Extensions.*` set stays because pwsh 7.6 does **not** ship
`Logging.Abstractions`/`DependencyInjection.Abstractions`/`Options`/`Primitives` (only 7.7.1+ does)
— iText references them, so on the pwsh 7.6 line they must resolve from `lib/`. Everything else —
duplicate versions, no-DLL placeholder packages, and the 22 pwsh-provided packages — is removed.

BouncyCastle remains deliberately absent (ADR 0001): only `itext.sign` needs it and AcroForm
filling never touches signing.

## Consequences

- Positive: `lib/` shrinks from 53 to 10 folders (64 MB → 21 MB including the `.nupkg` archives,
  15 MB without). Runtime behavior is unchanged: across all fill scenarios only `itext*`,
  `Microsoft.DotNet.PlatformAbstractions`, `Microsoft.Extensions.DependencyModel` and
  `Microsoft.Extensions.Logging` ever load from `lib/`; the rest of the kept set is the on-demand
  fallback for iText code paths the current scenarios don't hit (e.g. DI/Options in logging setup).
- Verified on pwsh 7.7.1/.NET 11.0.1: full Pester suite (Pester 5.7.1, fresh process)
  **197/197 passed**, smoke harness `test/test_FillPDF.ps1` all checks passed, plus a scenario
  probe (CSV flatten + editable read-back, `test1.pdf`, the ADR 0005 combination-fields fixture,
  extended mapping, XLSX/Notenzeugnis, windows-1252 CSV encoding) — all green with the minimized
  `lib/`. Safety on the pwsh 7.6/.NET 10 line rests on the TPA analysis above (that runtime is not
  installed here, so it was verified by package/ref-pack inspection, not execution).
- To re-add a removed package (e.g. if a future iText path needs one on a runtime that doesn't
  ship it): follow the download/verify/unpack/minimize procedure in ADR 0001 from nuget.org — the
  removed folders' `.nupkg` archives are gone with the folders, nuget.org is the source of truth.
- If the supported-runtime floor ever changes, re-run the framework-provided analysis: the
  removal set is only valid for pwsh 7.6+.

## Verification (reproduce)

- Per-folder DLL map vs `pwsh.deps.json` of pwsh 7.6.11 (win-x64 zip) / pwsh 7.7.1 install and the
  `Microsoft.NETCore.App.Ref` 10.0.16 / 11.0.1 packs: a folder is removable iff it is a duplicate
  version, contributes no DLL, or all its DLLs are resolvable in a pwsh process on both supported
  lines.
- `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"` → 197 passed, 0 failed.
- `pwsh -File test/test_FillPDF.ps1` → all checks passed.
