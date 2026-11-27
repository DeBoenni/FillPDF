# ADR 0003: Add XLSX input with ImportExcel while preserving CSV support

## Status

Accepted — 2026-11-27

## Context

- FillPDF originally accepted semicolon-delimited CSV data through `Import-SemicolonCsv`. That format remains useful for automation, explicit encoding control and existing callers, so adding Excel input must not replace or weaken the CSV path.
- Users also maintain source data directly in Excel workbooks. Requiring a manual CSV export adds an avoidable conversion step and introduces delimiter and encoding handling that XLSX does not need.
- `FillPdf.ps1` already has one public `-Data` parameter. The input format can therefore be selected from the resolved file extension without adding another mode parameter or duplicating the downstream PDF mapping and generation pipeline.
- The project considered Excel support in `docs/BACKLOG.md`, including the library choice, `.xls` versus `.xlsx`, and multiple-worksheet behavior. We decided to use the PowerShell module `ImportExcel`, support `.xlsx` only, and read the first worksheet.
- `ImportExcel` is different from the vendored iText dependency strategy in ADR 0001: it is a PowerShell module required only when XLSX input is selected. CSV-only use must not gain this dependency.

## Decision

- Keep both supported data formats:
  - `.csv` is read by `Import-SemicolonCsv` and remains semicolon-delimited. `-EncodingName` continues to apply to CSV.
  - `.xlsx` is read by `Read-ExcelData`, which uses `ImportExcel\Import-Excel`.
- `FillPdf.ps1` selects the reader from the resolved `-Data` file extension. Other extensions fail explicitly; FillPDF does not guess formats from file contents and does not fall back from one parser to another.
- XLSX support is deliberately limited to `.xlsx`. Legacy `.xls` and macro-enabled `.xlsm` are not part of the supported contract.
- `Read-ExcelData` reads only the first worksheet. There is no `-Sheet` parameter and no automatic search for a worksheet by name. This first-worksheet rule is intentional public behavior, not an implementation accident.
- `ImportExcel` is an external prerequisite for XLSX runs. FillPDF checks for the module and reports a clean error when it is unavailable. FillPDF does not install or update PowerShell modules at runtime and CSV-only runs must continue to work without `ImportExcel`.
- Both import functions return the same downstream shape: one PowerShell object per data row with column names exposed as properties. Mapping and PDF generation remain format-neutral.
- Shared documentation and code should use terms such as "data row" and "data column" where behavior applies to both CSV and XLSX; CSV-specific wording remains only where the delimiter or encoding behavior is involved.

## Consequences

- Positive: existing CSV callers stay compatible, including `-EncodingName`; Excel users can process `.xlsx` files directly without exporting to CSV first.
- Positive: the PDF mapping and generation pipeline remains unchanged because both readers expose the same row-object contract.
- Positive: extension-based dispatch is deterministic and easy to test; unsupported formats fail before they reach a parser.
- Positive: limiting XLSX to the first worksheet keeps the CLI and import contract small. Workbook authors control the selected data simply by placing it on the first sheet.
- Negative: XLSX users must install and maintain the external `ImportExcel` PowerShell module separately. Unlike iText, this dependency is not currently vendored in `lib/`.
- Negative: workbooks whose intended input is not the first worksheet must be reordered before use; FillPDF does not provide a sheet-selection option.
- Negative: `.xls` and `.xlsm` inputs require conversion to `.xlsx` or CSV before use.
- Security: XLSX workbooks join PDF, CSV, JSON mappings and paths as untrusted inputs. Workbook structure, cell types/formulas and values are data only and must never be passed to `Invoke-Expression`, a shell, or executable commands. Existing path validation, clean stderr errors and no-PII logging rules remain in force.
- Documentation and tests must cover both formats. In particular, tests should protect CSV backward compatibility, XLSX happy-path behavior, the first-worksheet rule, a missing `ImportExcel` module and rejection of unsupported extensions.
- `docs/BACKLOG.md` should no longer describe "Add Excel support" as an open idea. Any later proposal for `.xls`, `.xlsm`, multiple worksheets or a `-Sheet` parameter is a separate feature decision.

## Alternatives considered

- Replace CSV with XLSX — rejected: it would break an existing public input format and remove explicit text/encoding workflows without a need to do so.
- Vendor a .NET Excel library such as ClosedXML or EPPlus under `lib/` — rejected for the current implementation: `ImportExcel` provides the required `.xlsx` row import directly from PowerShell with less project-specific dependency-loading code. If the project later needs a fully vendored/offline XLSX stack, that change should get its own ADR.
- Support `.xls` as well as `.xlsx` — rejected for now: the required compatibility surface is XLSX. Supporting the legacy binary format adds parser/dependency complexity without a current requirement.
- Support `.xlsm` — rejected for now: macros are not needed for row import and broadening the accepted workbook formats increases the input surface without a current requirement.
- Add a `-Sheet` parameter — rejected for now: the desired behavior is to read the first worksheet. A parameter would enlarge the public CLI for a use case that is not currently required.
- Search worksheets automatically by name or content — rejected: implicit selection makes runs less predictable and creates ambiguity when workbooks contain multiple plausible sheets.
- Detect the format from file contents — rejected: extension-based routing is deterministic, transparent to users and simpler to validate and test.
