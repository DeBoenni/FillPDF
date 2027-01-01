# FillPDF

<p align="center">
  <a href="README.md">English</a> | <a href="READMEs/README.de.md">Deutsch</a>
</p>

FillPDF fills the AcroForm fields of a PDF template with values from a semicolon-delimited
CSV file or an Excel workbook (`.xlsx`) and writes one filled PDF per data row. Because
iText writes the values into the existing fields instead of drawing text onto the page,
the template's font, size, color and alignment of the fields are preserved.

The tool consists of the entry script `FillPdf.ps1` and the functions under `functions/`.
iText 9.8.1.1 and its dependencies are vendored unpacked into `lib/`; XLSX files are read
by the PowerShell module `ImportExcel`. There is no package manager for iText, no build
step and no network access at runtime.

## Features

Included:

- Data files as CSV (semicolon-delimited, encoding selectable) or as an Excel workbook
  (`.xlsx`, first worksheet only), selected by the file extension
- one output PDF per data row, keeping the template's field formatting
- JSON mapping with the direction PDF field name → data column name, validated against
  the template before the first file is written; extended with per-field sources
  (`column`/`variable`/`env`/`value`/`concat`) and modifiers (`dateFormat`, `separator`,
  `map`) as well as path, JSON-string and object inputs for `-Mapping`/`-Data`/`-Variables`
  ([ADR 0007](docs/adr/0007-extended-mapping-schema.md))
- checkbox and radio fields in PDF name notation (`/Yes`, `/Off`)
- optionally flattened output (default) or an editable AcroForm (`-NoFlatten`)
- explicit encoding of the CSV data file (`-EncodingName`)

Not included:

- Excel input from `.xls` or `.xlsm`; XLSX is read exclusively from the first worksheet,
  there is no sheet selection ([ADR 0003](docs/adr/0003-add-xlsx-import-with-importexcel.md))
- mapping formats other than JSON
- PDF signing (the BouncyCastle packages are deliberately not vendored, see
  [ADR 0001](docs/adr/0001-lib-nuget-vendoring-and-import.md))
- a size limit for input files (see
  [ADR 0002](docs/adr/0002-input-size-cap-deferred.md))
- log files; all feedback goes to the console

## Requirements

- PowerShell 7.6 LTS or 7.7.1+ (`#Requires -Version 7.6`). Verified with pwsh 7.6.10 and
  pwsh 7.7.1 (.NET 11.0.1) on Windows, and with pwsh 7.7.1 (.NET 11.0.1) on Debian 12
  (XLSX run via `ImportExcel`); other platforms are untested. Exactly .NET 11.0.0
  (pwsh 7.7.0) is rejected at startup: its runtime JIT bug can crash iText (see
  `docs/analyses/ERROR_setvalue-nre/` and ADR 0012).
- For CSV data files nothing else: the iText assemblies and their dependencies are
  loaded from `lib/`.
- For XLSX data files additionally the PowerShell module `ImportExcel`. If it is missing,
  the run aborts with a message before any PDF is written. FillPDF does not install or
  update the module itself; it is obtained once from the PowerShell Gallery and maintained
  by the user:

  ```powershell
  Install-Module ImportExcel -Scope CurrentUser
  Get-Module -ListAvailable ImportExcel
  ```

  Pure CSV runs work without this module.

## Installation from the release zip (minimal setup)

If you do not want to clone the repository, download the zip attached to the
[latest GitHub release](https://github.com/DeBoenni/FillPDF/releases/latest) and
extract it anywhere, for example:

```powershell
Expand-Archive -Path .\FillPDF-v1.0.0.zip -DestinationPath C:\Tools
cd C:\Tools\FillPDF-v1.0.0
```

The extracted folder is self-contained — `FillPdf.ps1`, `functions/` and `lib/`
must stay together, because the script loads the vendored iText assemblies from
`lib/` relative to itself. There is no build step and no network access at
runtime. CSV runs need nothing beyond PowerShell 7.6 LTS / 7.7.1+; XLSX runs
additionally need the `ImportExcel` module (see [Requirements](#requirements)).

```powershell
pwsh -File FillPdf.ps1 -Template template.pdf -Data data.csv `
    -Mapping mapping.json -OutputDir out
```

- `template.pdf` — your AcroForm PDF template
- `data.csv` — semicolon-delimited data; the first non-empty row holds the column
  names (or `data.xlsx`, first worksheet only)
- `mapping.json` — JSON object mapping PDF field name → data column, e.g.
  `{ "Textfeld 1": "Name" }`; it is validated against the template before the
  first file is written
- one filled PDF per data row is written to `-OutputDir` (default: `out\` next to
  the script), named `<template>_filled_<row>.pdf` unless the mapping uses the
  reserved `_fileName` key

See [Usage](#usage) for all parameters and [docs/mapping.md](docs/mapping.md) for
the extended mapping syntax. The zip ships under AGPL v3 — see the included
`LICENSE`.

## Quick start

```powershell
git clone https://github.com/DeBoenni/FillPDF.git
cd FillPDF
pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data test/test-data/data.csv `
    -Mapping test/test-mapping/mapping.json -OutputDir out
```

The run fills the template's fields with the single data row from `test/test-data/data.csv`,
writes `out/test_filled_1.pdf` and exits with code 0.

An Excel workbook as the data source works the same way once `ImportExcel` is installed:

```powershell
pwsh -File FillPdf.ps1 -Template test/pdf-templates/test_Notenzeugnis.pdf `
    -Data test/test-data/test_Notenzeugnis.xlsx `
    -Mapping test/test-mapping/mapping_Notenzeugnis.json -OutputDir out
```

The outputs are named `test_Notenzeugnis_filled_<row number>.pdf`; how many are produced is
determined by the number of data rows in the first worksheet.

## Usage

```text
pwsh -File FillPdf.ps1 -Template <template.pdf> -Data <data.csv|data.xlsx|json|object> -Mapping <mapping.json|json|object>
                        [-Variables <object|json|path>] [-OutputDir <dir>] [-EncodingName <encoding>] [-NoFlatten]
```

| Parameter       | Required | Default              | Meaning                                                                    |
|-----------------|----------|----------------------|----------------------------------------------------------------------------|
| `-Template`     | yes      | –                    | AcroForm PDF template. Read-only, never overwritten.                       |
| `-Data`         | yes      | –                    | Data source: path to a `.csv` (semicolon-delimited) or `.xlsx` (first worksheet), a raw JSON string with the rows, or an object (array of row objects, or a single object = one row); one data row per output document. |
| `-Mapping`      | yes      | –                    | Mapping source: path to a JSON file, a raw JSON string or an object — see “Mapping” ([ADR 0007](docs/adr/0007-extended-mapping-schema.md)). |
| `-Variables`    | no       | –                    | Per-run values as object, JSON string or JSON file; for mapping entries with the source `{ "variable": "…" }`. |
| `-OutputDir`    | no       | `out\` in the project folder | Target directory; created if missing.                              |
| `-EncodingName` | no       | `utf-8`              | Encoding of the CSV file, e.g. `windows-1252` or `iso-8859-1`; no effect for XLSX and object inputs. |
| `-NoFlatten`    | no       | off                  | Keeps the output AcroForm editable instead of flattening it.         |

Without `-OutputDir` the results land in `out\` next to `FillPdf.ps1` — not in the
current working directory.

### Data file

For a path, the extension of `-Data` determines the format; the file content is not
inspected. But `-Data` can also be a raw JSON string (array of row objects, or a single
object = one row) or an object directly — then no file is needed and `-EncodingName` has
no effect:

| Extension | Read by               | Rules                                                  |
|-----------|-----------------------|--------------------------------------------------------|
| `.csv`    | `Import-SemicolonCsv` | semicolon-delimited, header row, `-EncodingName` applies |
| `.xlsx`   | `Read-ExcelData`      | first worksheet, first row = column names              |

Any other extension is an error; FillPDF does not fall back to another reader.

#### CSV

- The delimiter is the semicolon; the first non-empty row is the header row with the
  column names, every further non-empty row yields one output document.
- Values containing a semicolon are quoted as usual in CSV (`"a;b"`).
- A file with no data row below the header is an error.
- `-EncodingName` applies only to `-Data`. For code pages like `windows-1252` the script
  registers the `CodePagesEncodingProvider`; UTF-8 files with BOM are read correctly.

#### XLSX

- Only the first worksheet of the workbook is read; other sheets are ignored and there is
  no parameter for sheet selection.
- The first row of the worksheet contains the column names, every further row with content
  yields one output document.
- A worksheet with no data row is an error.
- `-EncodingName` has no effect; XLSX stores text independently of the CSV encoding.
- `.xls` and `.xlsm` are not supported; such files must be saved as `.xlsx` or CSV first.
- Cell values are treated as data: FillPDF does not interpret them, it writes them as
  strings into the form fields via the mapping.

### Mapping

`-Mapping` accepts a **path to a JSON file**, a **raw JSON string** or an **object**
(hashtable/PSCustomObject) directly — in this order FillPDF checks whether the string is
an existing path, otherwise whether it is valid JSON; anything else is an error.

A detailed guide to creating mappings — `mapping.json` and PowerShell objects, including
the reserved `_fileName` key and `counter` — with examples and constraints is in
[docs/mapping.md](docs/mapping.md). Object inputs require calling `FillPdf.ps1` in the
same process (`& ./FillPdf.ps1 …`); across a `pwsh -File` process boundary objects are
serialized to strings and rejected — use a JSON string or a file path there.

The direction is fixed: **key = PDF field name**, **value = column name of the data file**
(short form) or an object describing where the field value comes from — the column may
come from a CSV file or from the first worksheet of an XLSX workbook.

```json
{
  "Textfeld 1": "LangerText",
  "Markierfeld 1": "MarkierungHier",
  "Markierfeld 2": "MarkierungDa",
  "Textfeld 2": "ComicText",
  "Kombinationsfeld 1": "Auswahl"
}
```

The header row in `test/test-data/data.csv` matches this mapping:
`LangerText;MarkierungHier;MarkierungDa;ComicText;Auswahl`.

Rules:

- Every mapped PDF field must exist in the template; otherwise the run aborts before any
  file is written.
- If a mapped column is missing in the data file, the run aborts with an error message.
- PDF fields without a mapping entry stay empty; the script names them at startup.
- Data columns without a mapping entry are ignored.
- Empty cells are set as an empty string.
- Checkbox and radio fields expect PDF name notation (`/Yes`, `/Off`). For `/Btn` fields
  the script strips the leading slash so the value matches the appearance state.

#### Field types and expected values

Which values iText (`SetValue`) expects per field type — the basis for writing mapping
files:

| PDF field | expected value | field type |
|---|---|---|
| Text field | any string (`""` clears the field) | `/Tx` |
| Checkbox | on-state name without slash (usually `Yes`), off = `Off` — in data/mapping: `/Yes`, `/Off` | `/Btn` |
| Radio group | export value of the desired element, e.g. `Option1`; `Off` clears the group | `/Btn` + `/Ff` bit 16 |
| Pushbutton | cannot be filled via `SetValue` | `/Btn` + `/Ff` bit 17 |
| Combobox | string; without the edit flag one of the `/Opt` values (export value) | `/Ch` + `/Ff` bit 18 |
| List field | like combobox; multiple selection via `/V` + `/I` | `/Ch` |
| Signature field | cannot be set via `SetValue` (only `PdfSigner`) | `/Sig` |

Valid values per field can be read from the template (`GetAppearanceStates()` for `/Btn`,
`GetOptions()` for `/Ch`). Details and iText background:
[PDF field types and expected values](docs/pdf-field-types.md).

#### Extended mapping (ADR 0007)

Each mapping value is either a string (column name — short form, as above) or an object
with **exactly one** source key and optional modifiers. The complete table of source keys
(`column`/`variable`/`env`/`value`/`concat`/`counter`) and modifiers
(`dateFormat`/`separator`/`map`) — with JSON and PowerShell examples — is in
[docs/mapping.md — Extended mapping](docs/mapping.md#extended-entries-adr-0007).

```json
{
  "Schulname":      { "variable": "SchoolName" },
  "Schulbezirk":    { "env": "DISTRICT" },
  "Schulform":      { "value": "Grundschule" },
  "Vorname/n Name": { "concat": ["Vorname", "Nachname"], "separator": " " },
  "Datum":          { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" },
  "Markierfeld 1":  { "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } },
  "Kombinationsfeld 1": { "column": "Auswahl", "map": { "1": "Eintrag1", "2": "Eintrag2", "3": "Eintrag3" } },
  "Note Deutsch":   "D"
}
```

Flow per entry (resolve parts → `null` to `''` → `dateFormat` or `[string]` →
`separator` join → strict `map` lookup → write into the field) and the full validation
rules — among others `dateFormat`+`map` on one entry are not allowed, an invalid
`dateFormat` aborts before the first PDF, unknown keys / multiple source keys / empty
`concat` are errors, missing sources and `map` misses name only the reference, never the
value — see
[docs/mapping.md — Constraints and validation rules](docs/mapping.md#constraints-and-validation-rules).

The mapping is declarative — it is never evaluated (no `"code"` key, no
`Invoke-Expression`). Per-row logic belongs to the calling program, which passes it on as
a derived `-Data` object or via `-Variables`.

The field names of a template can be read directly:

```powershell
. ./functions/Import-iText.ps1
. ./functions/Get-PdfFieldNames.ps1
Import-iText | Out-Null
Get-PdfFieldNames -Path ./test/pdf-templates/test.pdf
```

For `test/pdf-templates/test.pdf` these are `Kombinationsfeld 1`, `Markierfeld 1`,
`Markierfeld 2`, `Textfeld 1` and `Textfeld 2`.

## Run flow

```text
PDF template + data file (CSV or XLSX) + mapping.json → field values per row → iText fills the AcroForm → one PDF per row
```

1. Check required parameters, resolve `-Template` as a file.
2. Dot-source `functions/*.ps1` and load iText via `Import-iText`.
3. Normalize the mapping via `Resolve-Mapping` (path | JSON string | object); an empty or
   invalid mapping is an error before any PDF is written.
4. Read the template's field names and validate the mapping against them.
5. Create the output directory and read the data: for a `-Data` path by extension
   (`.csv` via `Import-SemicolonCsv`, `.xlsx` via `Read-ExcelData`), otherwise as a JSON
   string/object. Normalize `-Variables` the same way.
6. For each data row, map the values via `ConvertTo-FieldMap`, write the PDF and print
   the row to the console.

## Output

- File name: `<template name>_filled_<row number>.pdf`; the number counts the data rows
  from 1 (without header row, without empty rows) — regardless of whether the rows come
  from CSV or XLSX.
- Flattened by default: the values are fixed in the PDF, the AcroForm is removed. With
  `-NoFlatten` the fields stay editable.
- Files of the same name from an earlier run are overwritten; files produced by a larger
  earlier run remain.
- Console: one line per record (`Row 1: filled 5 field(s), saved to '...'`) and a final
  line with the number of written PDFs. `-Verbose` additionally shows the loaded
  assemblies.
- Exit code 0 when every row was written; 1 on invalid input or a failed row. Messages go
  to stderr as `Error: ...` and contain no field values. PDFs already written remain.

## Error cases

| Message (excerpt) | Cause |
|---|---|
| `missing -Template: path to the PDF form template is required` | Required parameter missing (likewise `-Data`, `-Mapping`) |
| `template PDF not found: '<path>'` | File does not exist |
| `-Data is neither an existing file nor valid JSON` | `-Data` string is neither an existing path nor valid JSON |
| `-Mapping is neither an existing file nor valid JSON` | `-Mapping` string is neither an existing path nor valid JSON |
| `mapping file has no entries: '<path>'` | Mapping JSON is empty |
| `unknown key 'x' in mapping entry for field 'y' ...` | Mapping entry contains an unknown key |
| `mapping entry must contain exactly one source key (column, variable, env, value, concat), field: 'y'` | Mapping entry has no or multiple source keys |
| `invalid dateFormat for field 'y': ...` | Invalid `dateFormat` in the mapping (aborts before the first PDF) |
| `dateFormat and map cannot be combined in one mapping entry, field: 'y'` | `dateFormat` and `map` on the same entry |
| `mapping refers to field(s) not present in the PDF: ...` | Field name in the mapping does not occur in the template |
| `no AcroForm fields found in template: '<path>'` | Template has no form fields |
| `output directory path is a file: '<path>'` | `-OutputDir` points to a file |
| `no data rows found in '<path>'` | CSV has only a header row, or the XLSX worksheet has only a header row |
| `Failed importing the Excel workbook '<path>' ... No column headers found on top row '1'` | XLSX worksheet without header row, e.g. an empty workbook |
| `unsupported data file format: '.xls'; supported formats are .csv and .xlsx` | `-Data` path does not end in `.csv` or `.xlsx` |
| `required PowerShell module 'ImportExcel' not found` | XLSX run without installed `ImportExcel` |
| `mapped columnName 'x' (for field 'y') not found in data row` | Mapped column missing in the data row |
| `variable 'x' (for field 'y') not found in -Variables` | `-Variables` does not contain the variable |
| `environment variable 'x' (for field 'y') is not set` | Environment variable is not set |
| `field 'y': no map entry for the resolved value (source: ...)` | Resolved value has no `map` entry |
| `Exception calling ".ctor" ... "PDF header not found."` | File under `-Template` is not a PDF |

iText errors are passed through unchanged and therefore appear in their .NET form. All
messages name only references (field, column, variable, environment variable names), never
field values.

## Project structure

| Path          | Purpose                                                                                 |
|---------------|-----------------------------------------------------------------------------------------|
| `FillPdf.ps1` | Entry point: validates the inputs, loads `functions/`, writes one PDF per row           |
| `functions/`  | one file per function, see below                                                        |
| `lib/`        | iText 9.8.1.1 runtime dependencies — 10 unpacked NuGet packages (runtime-needed subset, [ADR 0013](docs/adr/0013-minimize-lib-to-runtime-needed-packages.md)) |
| `test/`       | Smoke-test harness, Pester tests and synthetic fixtures under `test/pdf-templates/`, `test/test-data/` and `test/test-mapping/` |
| `docs/adr/`   | Architecture decision records (ADRs)                                                    |
| `out/`        | Default output directory, excluded via `.gitignore`                                     |
| `.vibe/`      | Skills, references and personas for working with AI agents; not part of the runtime     |
| `AGENTS.md`   | Conventions, layout and commands for humans and agents                                  |

## Functions

| Function               | Task                                                                                                                                          | Returns                                          |
|------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------|
| `Import-iText`         | loads the iText assemblies from `lib/` (per package the best loadable TFM folder, `itext.commons` first) and registers an `AssemblyResolve` fallback for transitive dependencies; calling it multiple times is safe | names of the loaded assemblies                   |
| `Import-SemicolonCsv`  | reads the semicolon-delimited CSV in the given encoding                                                                                       | one object per data row (column = property)      |
| `Read-ExcelData`       | reads the first worksheet of an XLSX workbook via the `ImportExcel` module; missing file, missing module and a sheet without data rows are errors | one object per data row (column = property)      |
| `Get-PdfFieldNames`    | reads the AcroForm field names of a PDF, read-only                                                                                            | sorted field names; empty if there is no AcroForm |
| `ConvertTo-DateString` | converts a value to a string; `DateTime`/`DateTimeOffset` with invariant-culture format, everything else with `[string]`                     | string                                           |
| `Resolve-JsonInput`    | shared detection for `-Mapping`/`-Data`/`-Variables`: path | JSON string | object                                                              | parsed object or the object itself               |
| `Resolve-Mapping`      | normalizes and validates the mapping (path | JSON | object) to field → entry (ADR 0007); checks `dateFormat` with a probe immediately          | `[ordered]` hashtable field → entry              |
| `ConvertTo-FieldMap`   | translates a data row via the mapping into PDF field name → value; entries as column short form or source object (`column`/`variable`/`env`/`value`/`concat` + `dateFormat`/`separator`/`map`), with `-Variables` | `[ordered]` hashtable                            |
| `Set-PdfFormFields`    | validates the field names, sets the values, optionally flattens and writes the output PDF                                                     | none; writes the file                            |

`Get-PdfFieldNames` and `Set-PdfFormFields` require `Import-iText` to have run first.

## Tests

Changes to FillPDF are checked on two levels:

- Pester tests under test/*.Tests.ps1 for functions, integration points and regressions
- Smoke test via test/test_FillPDF.ps1 for the complete CLI flow of FillPdf.ps1

Full verification:

```powershell
Invoke-Pester -Path ./test -Output Detailed
pwsh -File test/test_FillPDF.ps1
```

Both test runs must pass before a behavior change is complete.

**The full guide to writing and running tests is in docs/testing.md.**

## Documentation

- [ADR 0001](docs/adr/0001-lib-nuget-vendoring-and-import.md) — vendor NuGet packages
  unpacked in `lib/` and load them via `Import-iText`.
- [ADR 0002](docs/adr/0002-input-size-cap-deferred.md) — input files stay unlimited; an
  opt-in parameter is planned if the need arises.
- [ADR 0003](docs/adr/0003-add-xlsx-import-with-importexcel.md) — XLSX input via the
  `ImportExcel` module, first worksheet only, `.xlsx` only, CSV stays usable unchanged.
- [ADR 0007](docs/adr/0007-extended-mapping-schema.md) — extended mapping schema
  (sources `column`/`variable`/`env`/`value`/`concat`, modifiers `dateFormat`/`separator`/`map`)
  and path | JSON | object inputs for `-Mapping`/`-Data`/`-Variables`.
- [ADR 0009](docs/adr/0009-output-file-name-template.md) — custom output file names via the
  reserved mapping key `_fileName` + `counter`.
- [docs/mapping.md](docs/mapping.md) — guide to creating mappings (`mapping.json` and
  PowerShell objects) with examples and constraints.
- [docs/BACKLOG.md](docs/BACKLOG.md) — ideas and enhancements under consideration, with
  status, priority and open questions.

## Development

- Conventions are in [AGENTS.md](AGENTS.md): one function per file with comment-based
  help, `[CmdletBinding()]`, `-LiteralPath` for paths from outside,
  `$ErrorActionPreference = 'Stop'` in scripts, iText types only after `Import-iText`.
- Every behavior change gets a test that fails without it; then run
  `Invoke-Pester -Path ./test` and `pwsh -File test/test_FillPDF.ps1`.
- Design decisions are recorded as consecutively numbered ADRs in `docs/adr/`.
- Packages under `lib/` are not patched but replaced as a whole and verified against the
  `.nupkg.sha512` (procedure in ADR 0001).

## Security and data

- PDF, data files (CSV and XLSX), mapping and all paths are untrusted: paths are checked
  and resolved, field names validated against the template, cell and field values used
  exclusively as strings. There is no `Invoke-Expression` on input data.
- The template is never overwritten; writing happens exclusively into `-OutputDir`.
- Error messages go to stderr, without field values and without a stack trace.
- Inputs are not size-limited ([ADR 0002](docs/adr/0002-input-size-cap-deferred.md)):
  a corrupt or hostile PDF costs parse time and memory instead of being rejected early.
  FillPDF is a local single-user tool and not intended as a service for third-party
  uploads.
- Real data and filled PDFs do not belong in the repository; `out/` and `*.log` are
  excluded via `.gitignore`.
- The `ImportExcel` module is not part of the repository: FillPDF does not ship it,
  install it or update it. It is only loaded during an XLSX run; installation and updates
  are the user's responsibility, including the version of this parser.
- iText is licensed under AGPL v3. The license files are in `lib/itext.9.8.1.1/`
  (`LICENSE.md`, `gnu-agpl-v3.0.md`); anyone redistributing FillPDF or running it as a
  service must comply with the AGPL terms.
