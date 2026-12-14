# Security Checklist — FillPDF (PowerShell / local CLI)

Quick reference for securing this project. FillPDF is a local PowerShell 7 tool that parses
untrusted PDF files and fills their AcroForm fields using iText (vendored in `lib/`). There is
no web server, no database, and no auth — the checklist below replaces the usual web-app one.
Use it alongside the `security-and-hardening` skill.

## Threat Model (Start Here)

Trust boundaries — where untrusted data enters:

- [ ] **Input PDF files** — arbitrary bytes parsed by iText (`PdfReader`). A malicious PDF is the main attack surface: parser bugs, decompression bombs, huge embedded objects.
- [ ] **Data files** — CSV (`Import-SemicolonCsv`) and XLSX (`Read-ExcelData` via `ImportExcel`). Column names, cell values and worksheet contents come from data the user supplies; they are written into the output PDF and, in the test harness, echoed to the console.
- [ ] **CLI arguments / paths** — `-Template`, `-Data`, `-Mapping`, `-OutputDir` (entry point) and `-LibPath` (`Import-iText`) are paths and strings from the caller (or from a job payload on a shared machine).
- [ ] **Vendored assemblies in `lib/`** — trusted only as far as their provenance is verified (sha512) and pinned.
- [ ] **External `ImportExcel` module** — not vendored; it is resolved from the machine's module path and parses the workbook. Its provenance and version are outside this repo's control.

Assets worth protecting:

- [ ] Filled output PDFs — they can contain **PII** (names, addresses, …) once real data is used.
- [ ] The machine running pwsh — the tool writes files and loads assemblies; keep both contained.
- [ ] The repo — no secrets, no real PII in fixtures.

Run STRIDE per boundary (Spoofing, Tampering, Repudiation, Info disclosure, DoS, Elevation).

## Input Validation

- [ ] Validate every path argument with `Test-Path -LiteralPath ... -PathType Leaf` before use; use `-LiteralPath` everywhere so wildcard characters in filenames are not interpreted.
- [ ] Resolve paths with `Resolve-Path` before acting on them; never concatenate untrusted names into a path without checking the result stays under the intended root.
- [ ] Validate field names against the PDF's actual form fields (unknown names must throw — `Set-PdfFormFields` already does this; keep it).
- [ ] Treat data values (CSV and XLSX) as data, never as code: no `Invoke-Expression`, no passing values to a shell or to .NET APIs that interpret markup (iText field values are plain strings — keep it that way).
- [ ] Do not evaluate workbook formulas, macros or external links from an XLSX file; `.xlsm` is not an accepted format at all.
- [ ] Handle parser exceptions from iText (and from the XLSX reader) as expected input errors, not crashes: a malformed PDF or workbook must produce a clean error message and a non-zero exit, not an unhandled stack trace.

## Destructive Path Operations (writing output PDFs)

Resolve first, then decide — and treat the result as a candidate, not as authorization:

```powershell
# Containment for an output path named by data: resolve symlinks BEFORE the check.
$target = (Resolve-Path -LiteralPath $candidate).Path   # fails cleanly if missing
$root   = (Resolve-Path -LiteralPath $OutputDir).Path
$rel    = [System.IO.Path]::GetRelativePath($root, $target)
if ($rel -eq '..' -or $rel.StartsWith("..$([System.IO.Path]::DirectorySeparatorChar)") -or [System.IO.Path]::IsPathRooted($rel)) {
    throw "refusing: output path outside '$root' ($target)"
}
```

- [ ] Never overwrite the input PDF — always write to a separate output directory (`out/`).
- [ ] Create the output directory explicitly (`New-Item -ItemType Directory -Force`) instead of relying on iText to create it.
- [ ] Check/use TOCTOU: prefer overwriting a file you created in this run over deleting anything named by data.

## Secrets, PII, and Logging

- [ ] No secrets in code, scripts, or git history (`git diff --cached -i -G'password|secret|api_key|token' --name-only` before committing; any output means review first).
- [ ] `.gitignore` already covers `.env`-style files and NuGet artifacts — keep it that way; never add a `.env`.
- [ ] **Do not log row data or field values in production paths** — the entry point prints only row counts and output paths; `test/test_FillPDF.ps1` prints the expected and actual values of its synthetic fixtures. Real PII must never land in console logs or committed files.
- [ ] Test fixtures (`test/pdf-templates/`, `test/test-data/`) must stay synthetic — no real personal data.
- [ ] Error messages go to stderr with a clean prefix (`[Console]::Error.WriteLine("Error: ...")`), exit code 1 — no stack traces or internal paths leaked to casual output.

## Dependency Security (vendored NuGet in `lib/`)

For iText there is no package manager at runtime: `lib/` is its supply chain. See `docs/adr/0001`
for the layout. `ImportExcel` is a separate, external dependency — see below.

- [ ] Add/update packages only by downloading the `.nupkg` from `https://api.nuget.org/v3-flatcontainer/<id>/<version>/<id>.<version>.nupkg` and unpacking to `lib/<PackageId>.<Version>/`.
- [ ] Verify the committed `.nupkg.sha512` against the downloaded `.nupkg` before committing a new package.
- [ ] Keep versions pinned; record every added/removed package in a new ADR under `docs/adr/`.
- [ ] License: iText core is **AGPL v3** (`lib/itext.9.8.1.1/gnu-agpl-v3.0.md`) — any distribution of this tool (or of modified iText) must comply; keep the license files in `lib/`.
- [ ] `itext.sign` is deliberately unusable (BouncyCastle packages not vendored, per ADR 0001) — do not "fix" this silently; it is a recorded decision.
- [ ] If a vulnerability is reported against iText, update the vendored package and re-verify the sha512; do not patch DLLs in place.

## Dependency Security (`ImportExcel`, external module)

XLSX parsing is not covered by `lib/`: `Read-ExcelData` loads the `ImportExcel` module from the
machine's module path.

- [ ] Install it only from the PowerShell Gallery (`Install-Module ImportExcel -Scope CurrentUser`) on a machine you control; never from an arbitrary path or a copy inside the repo.
- [ ] FillPDF must not install, update or download modules at runtime — it only checks `Get-Module -ListAvailable`. Keep it that way (ADR 0003).
- [ ] CSV-only runs must not require or import the module; keep the check inside `Read-ExcelData`.
- [ ] Treat the module like any other parser dependency: keep it current, and note its version alongside any XLSX-related bug report.

## Malicious-PDF Handling

- [ ] Keep the vendored iText version current; parser CVEs are the realistic risk.
- [ ] Reject absurd inputs early (size cap on input PDF and data file) before handing them to iText or the XLSX reader. Not currently enforced by `FillPdf.ps1` — deferred to an opt-in parameter, see `docs/adr/0002-input-size-cap-deferred.md`; the XLSX decompression-bomb vector (Sunfire Review F1, CWE-409) is the same accepted deferral, see `docs/adr/0008-xlsx-decompression-cap-deferred.md`.
- [ ] Wrap the whole fill operation in try/catch; on parser failure, report the file name and exit non-zero without writing a partial output PDF.
- [ ] Do not auto-open generated PDFs; the user opens them.

## OWASP Top 10 Quick Reference

Kept for compatibility with `skills/security-and-hardening/references/hardening-patterns.md`.
Only the rows that can apply to a local file-processing tool are marked.

| # | Vulnerability | Applies here? | Prevention |
|---|---|---|---|
| 1 | Broken Access Control | No (no auth) | — |
| 2 | Cryptographic Failures | No (no crypto; signing intentionally unsupported) | — |
| 3 | Injection | **Yes** — field values / paths must never reach a shell or evaluator | Treat all input as data; validate paths; no `Invoke-Expression` |
| 4 | Insecure Design | **Yes** | Threat model above; ADR for design decisions |
| 5 | Security Misconfiguration | Limited | Pinned, verified vendored deps; no secrets in repo |
| 6 | Vulnerable Components | **Yes** — iText parses untrusted PDFs, `ImportExcel` parses untrusted workbooks | Keep `lib/` current; verify sha512; ADRs for changes; keep the module current |
| 7 | Auth Failures | No | — |
| 8 | Data Integrity Failures | **Yes** — output PDFs are the product | Never overwrite input; resolve paths before write; verify reads |
| 9 | Logging Failures | **Yes** — no PII/secrets in logs | Clean stderr messages; synthetic fixtures only |
| 10 | SSRF | No (no outbound requests) | Do not add network calls without an ADR |
