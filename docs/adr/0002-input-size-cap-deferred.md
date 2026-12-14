# ADR 0002: Leave input file size uncapped, revisit as an opt-in parameter

## Status

Accepted — 2026-11-26

## Context

- `FillPdf.ps1` is the entry point and receives three untrusted inputs: `-Template` (PDF),
  `-Data` (CSV) and `-Mapping` (JSON). Its validation block checks that each path exists as a
  file (`Test-Path -LiteralPath ... -PathType Leaf`) and resolves it (`Resolve-Path`) before
  use; nothing in the current version limits how large those files may be.
- An earlier draft of `FillPdf.ps1` rejected any input above a hardcoded limit
  (`$maxInputFileSize = 100MB`, with an `Input file too large` error). The value was a guess:
  no requirement, template or batch size defined a maximum, and the caller had no way to
  override it — a legitimate run above the limit could only proceed by editing the script.
- The rule behind that draft comes from the repo's security guidance: the hard rules in
  `AGENTS.md` ("size-cap absurd inputs before parsing") and
  `.vibe/references/security-checklist.md` ("Reject absurd inputs early (size cap on input
  PDF/CSV) before handing them to iText"), both aimed at the malicious-PDF threat model. Both
  now point at this ADR instead of restating the rule.
- FillPDF is a local, single-user CLI: the inputs come from the same operator who starts the
  run, and the tool has no network, no service and no other tenants. A byte cap is also a weak
  proxy for the actual risk — a small PDF with a heavily compressed object stream or many
  pages can cost the parser far more than a large, plain one.

## Decision

1. **No size cap in `FillPdf.ps1`.** The hardcoded `$maxInputFileSize` constant and its check
   are removed. Input validation is limited to required parameters, existence, file-versus-
   directory and path resolution; iText and `ConvertFrom-Csv` receive the files as given.
2. **If a limit returns, it is an explicit opt-in parameter.** The intended shape is
   `-MaxInputFileSize <bytes>` (or a comparable named parameter) on `FillPdf.ps1`, with no
   limit as the default, checked in the same input-validation block that already runs before
   `Import-iText`. Callers that run FillPDF against job payloads, shared-machine files or
   other people's data can then opt in; the behavior stays tunable without editing the script.
3. **The limit is policy of the entry point, not of the functions.** `Import-SemicolonCsv`,
   `Get-PdfFieldNames` and `Set-PdfFormFields` keep taking whole files; they do not grow a
   size parameter. A `-MaxInputFileSize` check therefore belongs in `FillPdf.ps1` only.

## Consequences

- Positive: legitimate large data files and templates work without a code change; there is no
  arbitrary threshold to justify or maintain; the entry point stays small and its validation
  stays about paths, not about magnitudes.
- Negative: `FillPdf.ps1` currently does not satisfy the size-cap item of
  `.vibe/references/security-checklist.md`; an absurd input costs parse time and memory
  instead of failing fast, so a hostile PDF is bounded only by available memory.
- Still in force: paths are validated and resolved before use, the template PDF is never
  overwritten (outputs go to the output directory only), mapped field names are checked
  against the template up front, and any failure ends in a clean `Error: ...` on stderr with
  exit code 1 — without a stack trace and without field values. Rows already written before a
  failure remain on disk.
- Revisit trigger: add the opt-in parameter when FillPDF is driven by payloads it did not
  receive from its own operator, or when a run is reported to hang or exhaust memory on a
  single input. When the parameter is added, record it in a new ADR that supersedes this one
  and update the checklist item.
- The same decision covers the XLSX path: Sunfire Review finding F1 (Low, CWE-409,
  decompression bomb via a crafted `.xlsx` parsed in `Read-ExcelData`) is recorded in
  `docs/adr/0008-xlsx-decompression-cap-deferred.md`, which defers to this ADR's opt-in
  parameter.

## Alternatives considered

- **Keep the hardcoded 100 MB cap** — rejected: the number was unjustified, the caller could
  not raise it, and hitting it turned a valid run into an error the user could only fix by
  editing the script.
- **Mandatory cap with a larger default** — rejected for now: a different arbitrary number
  with the same failure mode when it is wrong; the opt-in parameter covers the same need
  without a default that guesses.
- **Cap inside `Import-SemicolonCsv` / `Set-PdfFormFields`** — rejected: it would duplicate
  policy across every function and break callers that legitimately pass large files (the
  test harness among them); the decision belongs where the inputs are chosen.
- **Cap page count or object count instead of bytes** — deferred, not adopted: closer to the
  real parser cost, but it requires opening the PDF and walking its structure, which is the
  work we would be trying to avoid.
