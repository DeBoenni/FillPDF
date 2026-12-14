# ADR 0008: Defer a decompression/size cap for untrusted XLSX input (Sunfire Review F1, CWE-409)

## Status

Accepted (deferred) — 2026-12-08

## Context

- Sunfire Review finding **F1 (Low, CWE-409 — Improper Handling of Highly Compressed Data)**
  in `functions/Read-ExcelData.ps1`.
- **Source**: `[System.IO.File]::Open($resolvedPath, ...)` at `functions/Read-ExcelData.ps1:37`
  — the bytes of the untrusted `.xlsx` data file passed as `-Data` to `FillPdf.ps1` and
  forwarded as `-Path` (`FillPdf.ps1:188`). **Sink**: `$rows = @(ImportExcel\Import-Excel
  -ExcelPackage $package)` at line 45, which materializes the entire first worksheet.
- The repo's threat model (`.vibe/references/security-checklist.md`, threat-model items for
  data files and the external `ImportExcel` module) treats worksheet contents and the
  ImportExcel parse of the workbook as untrusted input.
- An `.xlsx` file is a ZIP of XML parts. `Read-ExcelData` opens the file via a raw
  `FileStream` (lines 37-42) into `[OfficeOpenXml.ExcelPackage]::new($stream)` (line 43) and
  then loads the whole first worksheet. No file-size, decompressed-size or row-count limit
  exists anywhere in the file, so a crafted workbook with a highly compressed sheet forces the
  process to allocate far more memory than the file's on-disk size suggests — a decompression
  bomb against the machine running FillPDF.
- **Why Low, not higher**: EPPlus has no VBA engine and does not evaluate formulas, so macros
  and formulas are never executed. The harm is limited to resource exhaustion (memory/CPU) of
  the operator's machine — hang or crash of the run — with no code execution and no data
  disclosure.
- **Path discipline is otherwise correct**: `Test-Path` and `Resolve-Path` use `-LiteralPath`
  and the stream is opened on the resolved path, so wildcard characters in a filename are not
  re-interpreted. The `$Path` itself is the operator's own CLI argument (`FillPdf.ps1 -Data`),
  which per the evidence rules is not an attack, and the throw messages at lines 22/53 only
  echo that operator input.

## Decision

The decision is the same as for the uncapped untrusted input PDF/CSV in
`docs/adr/0002-input-size-cap-deferred.md`:

1. **No size, decompressed-size or row-count cap in `Read-ExcelData`.** The XLSX path is
   treated exactly like the PDF and CSV paths: input validation stays about paths and existence,
   not magnitudes, and EPPlus/ImportExcel receive the file as given.
2. **If a limit returns, it is an explicit opt-in parameter on the entry point**
   (per ADR 0002's shape, `-MaxInputFileSize <bytes>` on `FillPdf.ps1`, no limit by default),
   covering PDF, CSV and XLSX uniformly. A byte cap is a weak proxy for a ZIP-based format —
   the real cost is the decompressed size — but a per-format decompressed-size limit belongs to
   the same opt-in mechanism, not to a hardcoded constant inside `Read-ExcelData`.
3. **The limit is policy of the entry point, not of the function.** `Read-ExcelData` keeps
   taking a whole file; it does not grow a size parameter.

## Consequences

- Positive: legitimate large workbooks work without a code change; no arbitrary threshold to
  justify or maintain; the XLSX reader stays small.
- Negative: `Read-ExcelData` does not satisfy the "reject absurd inputs early" item of
  `.vibe/references/security-checklist.md`; a hostile workbook is bounded only by available
  memory, so a small crafted file can hang or crash the run (cost far greater for the victim
  than the attacker's small file). This is the accepted residual risk of finding F1.
- Still in force: paths are validated and resolved with `-LiteralPath` before use, the module
  check stays inside `Read-ExcelData` so CSV-only runs never load `ImportExcel` (ADR 0003),
  and failures end in a clean error with a non-zero exit — no stack trace, no row data.
- Revisit trigger: same as ADR 0002 — add the opt-in parameter when FillPDF is driven by
  payloads it did not receive from its own operator, or when a run is reported to hang or
  exhaust memory on a single workbook. When the parameter is added, record it in a new ADR
  that supersedes both 0002 and this one, and update the checklist item.

## Alternatives considered

- **Hardcoded byte cap on the `.xlsx` file** — rejected: same unjustified-number problem as in
  ADR 0002, and a byte cap does not bound the decompressed size of a ZIP-based workbook anyway.
- **Cap inside `Read-ExcelData` (row count or decompressed bytes after parse)** — rejected:
  duplicates policy in the function, and the damage (allocation) happens during the parse, so
  a post-parse row count would not prevent it.
- **Reject workbooks whose ZIP entries expand beyond a ratio** — deferred, not adopted: closer
  to the real risk, but it means walking the archive structure ourselves, which is the work we
  would be trying to avoid; it belongs to the opt-in entry-point parameter if a limit returns.
