# ADR 0001: Vendor NuGet dependencies unpacked in `lib/` and load them with `Import-iText`

## Status

Accepted — 2026-11-26. Updated 2026-12-20: the full 53-folder closure was minimized to the 10
runtime-needed packages — see ADR 0013 (the removed folders are recoverable from nuget.org via
the procedure below).

## Context

- FillPDF is a PowerShell 7 script tool (no `.csproj`, no `packages.config`): `FillPdf.ps1`
  dot-sources `functions/*.ps1` and then runs the fill.
- PDF work uses iText `9.8.1.1` (community core, AGPL). The tool only ever runs under
  PowerShell 7 (pwsh 7.x on .NET), so the `netstandard2.0` assets are used; the
  .NET Framework 4.6.1 assets are not needed.
- iText's own dependencies — above all `itext.commons`, which every `itext.*.dll`
  references — plus their transitive closure must be resolvable at runtime.
  The BouncyCastle packages (`BouncyCastle.Cryptography`, `itext.bouncy-castle-adapter`,
  `itext.bouncy-castle-fips-adapter`) are deliberately **not** vendored: they are only
  needed by `itext.sign`, which AcroForm filling never touches.

## Decision

1. **Vendored packages in `lib/`**: unpacked NuGet packages live as flat folders
   `lib/<PackageId>.<Version>/` (nuget-install layout), minimized to what pwsh 7 can
   actually load: per package only the `netstandard*` TFM folders are kept (or, for
   packages without any, the single highest `net4x` folder as last-resort fallback);
   `ref/`, `runtimes/`, `build*/`, `analyzers/` and icon PNGs are dropped. The committed
   `.nupkg` archive in each folder retains the full original package for verification and
   re-extraction. `lib/` holds the full transitive dependency closure of
   `itext 9.8.1.1` (53 package folders), restored once from nuget.org. `lib/` is committed
   to git, including the `.nupkg` files (un-ignored via `!lib/**/*.nupkg` in `.gitignore`).
   To add or update a package: download the `.nupkg` from
   `https://api.nuget.org/v3-flatcontainer/<id>/<version>/<id>.<version>.nupkg`
   (or `dotnet restore` a scratch project), verify it against a freshly computed
   `.nupkg.sha512`, unpack it to `lib/<PackageId>.<Version>/`, then apply the same
   minimization (keep only `netstandard*` / best `net4x` under the package's `lib/`,
   drop `ref/`, `runtimes/`, `build*/`, `analyzers/`, `*.png`).
2. **Loading via `functions/Import-iText.ps1`**: `FillPdf.ps1` dot-sources all of
   `functions/` and calls `Import-iText` once at startup. The function:
   - picks, per package, the best TFM folder the current runtime can load
     (highest `netX.Y` ≤ runtime version, else highest `netstandard`, else `net4x`);
   - loads all `itext*.dll` via `[Reflection.Assembly]::LoadFrom`, `itext.commons` first,
     skipping already-loaded assemblies (idempotent);
   - registers an `AppDomain.AssemblyResolve` fallback that serves any assembly the
     runtime cannot resolve itself from the `lib/` map. The map is stored via
     `AppDomain.SetData`, because event handlers do not reliably see `$script:` variables
     that were set inside a function.

   Assemblies loaded this way live in the process-wide AppDomain, so once `Import-iText`
   returns, iText types are directly usable in the main runspace of `FillPdf.ps1`.
3. **PowerShell 7 only**: net461-only transitive dependencies (`Newtonsoft.Json` 13.0.1,
   `System.Security.AccessControl` 6.0.1) are intentionally not vendored.

## Consequences

- Positive: no package manager or network access needed at runtime; loading is explicit,
  idempotent and works on any pwsh 7.x; verified end-to-end (create template PDF → fill
  AcroForm field → read value back).
- Negative: `lib/` is committed to the repo (size — minimized to the loadable TFM assets
  plus the `.nupkg` archives); signing via `itext.sign` is
  unavailable until the BouncyCastle packages are vendored; `Import-iText` must run before
  any iText type is used.
- Gotchas encoded in `Import-iText.ps1`: the resolve handler's parameters must not be
  named `$args` (automatic variable — silently breaks event-argument binding), and the
  handler must return exactly one value (an `Assembly` or `$null`); any extra pipeline
  output fails the load with `E_NOINTERFACE`.

## Alternatives considered

- `PackageReference` + `dotnet restore` — rejected: the repo has no project file, it is a
  pure PowerShell script.
- `Add-Type -Path` for every DLL — rejected: does not resolve transitive dependencies.
- `packages.config` / `nuget.exe install` — rejected: legacy workflow, needs nuget.exe,
  different folder layout.
