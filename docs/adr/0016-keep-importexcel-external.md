# ADR 0016: Keep ImportExcel external — do not vendor it into lib/

## Status

Accepted — 2027-01-01

## Context

- Go-public preparation (`docs/plans/go-public/plan.md`) raised the question of
  distributing the ImportExcel PowerShell module inside `lib/` so that FillPDF runs
  self-contained, without extra downloads, for XLSX input.
- ADR 0003 deliberately made ImportExcel an external prerequisite: FillPDF checks for
  the module and reports a clean error when it is unavailable, never installs or updates
  PowerShell modules at runtime, and CSV-only runs must keep working without it. Its
  alternatives section already rejected vendoring a .NET Excel library, noting that a
  fully vendored/offline XLSX stack would need its own ADR.
- Licensing check for the go-public release (2027-01-01):
  - ImportExcel itself is Apache-2.0 — permissive; vendoring it would be
    unproblematic on its own.
  - ImportExcel bundles `EPPlus.dll`. Since EPPlus 5, EPPlus is licensed under
    Polyform Noncommercial 1.0.0, which is not an open-source license: free only for
    noncommercial use; any commercial use (including internal use within a company)
    requires a paid EPPlus license. Older ImportExcel versions bundled EPPlus 4.x,
    which was LGPL — also carrying redistribution obligations.
  - EPPlus 5+ throws a `LicenseException` at runtime unless the application sets a
    license context (`NonCommercialPersonal`/`NonCommercialOrganization`) or a
    commercial license key in code.

## Decision

- Keep ImportExcel as an external prerequisite exactly as ADR 0003 specifies. Do not
  vendor ImportExcel (or EPPlus) into `lib/` and do not ship them in the release zip.
- The go-public README documents `Install-Module ImportExcel` as the XLSX-only
  prerequisite; CSV runs stay dependency-free beyond the vendored iText.
- If a fully offline/self-contained XLSX stack ever becomes a requirement, it gets its
  own ADR and must use a permissively licensed library (e.g. ClosedXML, MIT) — not
  ImportExcel/EPPlus.

## Consequences

- Positive: no license-compliance burden is added on top of the existing AGPL v3
  (iText) obligations; the release zip stays minimal (~3.4 MB, go-public plan Task 5).
- Positive: ADR 0003 behavior is unchanged — clean error when ImportExcel is missing,
  no runtime installs, CSV path untouched.
- Negative: XLSX users must install and maintain ImportExcel separately; "runs by
  itself without extra downloads" is not achieved for the XLSX path.
- Licensing: vendoring ImportExcel would have redistributed `EPPlus.dll` under
  Polyform Noncommercial — restricting the field of use for every FillPDF user,
  requiring commercial FillPDF users to hold their own EPPlus license, and forcing
  FillPDF to set an EPPlus license context in code on the user's behalf. This is
  incompatible with an open-source go-public.
- Supply chain: had it been vendored, FillPDF would own EPPlus security updates, and
  the `lib/` loading model (minimized NuGet TFM assets via `Import-iText`, ADR 0001 /
  ADR 0013) would not fit a PowerShell module.

## Alternatives considered

- Vendor ImportExcel into `lib/` — rejected: the module is Apache-2.0, but the bundled
  `EPPlus.dll` is Polyform Noncommercial (LGPL for EPPlus 4.x); redistribution
  restricts users' field of use and adds license-context obligations.
- Vendor EPPlus directly — rejected: same Polyform Noncommercial license problem.
- Vendor a permissively licensed .NET Excel library (e.g. ClosedXML, MIT) — deferred:
  a possible future path for offline XLSX, but there is no current requirement; it
  would need its own ADR (as ADR 0003 anticipated).
- Keep ImportExcel external — chosen: matches ADR 0003; the prerequisite is documented
  prominently in the README instead.
