# Backlog

Feature ideas and enhancements under consideration for FillPDF.

---

## Add Excel support

**Status:** Idea  
**Priority:** TBD  
**Effort:** TBD

### Description

Extend FillPDF to accept Excel files (`.xlsx`, `.xls`) as a data source in addition to the
current semicolon-delimited CSV. Each worksheet row would map to one output PDF, analogous
to the current CSV-row behavior.

### Motivation

Users often maintain their data in Excel rather than CSV. Supporting `.xlsx` directly removes
the manual export-to-CSV step and reduces formatting errors (encoding, delimiter issues).

### Considerations

- Dependency: a lightweight, license-compatible .NET Excel library (e.g. ClosedXML or
  EPPlus) would need to be vendored into `lib/` following the same pattern as iText
  (see `docs/adr/0001`). AGPL/commercial licensing must be evaluated.
- Semicolon-CSV parsing is encoding-sensitive (see `Import-SemicolonCsv.ps1`); Excel support
  would sidestep encoding issues but introduce new ones (formulas, cell types, merged cells).
- The `-Data` parameter of `FillPdf.ps1` should auto-detect the format by file extension.

### Open questions

- Which Excel library? (license, size, transitive dependencies)
- Support `.xls` (legacy binary) or `.xlsx` only?
- Multiple worksheets — use the first sheet, or a `-Sheet` parameter?

---

## Add logging

**Status:** Idea  
**Priority:** TBD  
**Effort:** TBD

### Description

Add structured logging to FillPDF so that each run records what it did: input files,
mapping used, number of PDFs written, per-row success/failure, and errors — without
leaking sensitive data (see `.vibe/references/security-checklist.md`).

### Motivation

Currently `FillPdf.ps1` writes progress to the console only. When filling hundreds of PDFs,
there is no persistent record of which rows succeeded or failed, making it hard to audit
or resume a partial run.

### Considerations

- Log destination: a `.log` file next to the output directory (gitignored), or opt-in via a
  `-LogFile` parameter.
- Log levels: `Information` (default) vs. `Verbose`/`Debug` for per-field detail.
- Must not log row data or field values (PII risk) — log row identifiers/indices only.
- Errors should still go to `[Console]::Error.WriteLine("Error: ...")` with `exit 1`
  per the project convention; the log complements, not replaces, that.

### Open questions

- Use PowerShell's built-in transcript logging, or a small custom logger?
- Log file naming: timestamped per run, or a single append-only file?
