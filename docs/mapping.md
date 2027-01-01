# Creating mappings — `mapping.json` and PowerShell objects

<p align="center">
  <a href="mapping.md">English</a> | <a href="de/mapping.md">Deutsch</a>
</p>

The mapping describes, per PDF field, where its value comes from: a column of the data
file, `-Variables`, an environment variable, a literal, composed of several parts
(`concat`), or a row counter (`counter`). This guide shows with examples how a mapping is
structured and in which forms `-Mapping`, `-Data` and `-Variables` can be passed, and lists
the rules and constraints that apply when creating one.

Schema decisions: [ADR 0007](adr/0007-extended-mapping-schema.md) (extended entries and
object inputs), [ADR 0009](adr/0009-output-file-name-template.md) (reserved `_fileName` key
+ `counter`). Overview of all parameters: README, sections “Usage” and “Mapping”. Ready-made
examples live under `test/test-mapping/`.

## Basic idea

- The direction is fixed: **key = PDF field name**, **value = source of the field value**.

- `-Mapping`, `-Data` and `-Variables` each accept the same three input forms. Detection
  checks in this order: 1) **path** to a JSON file (the string is an existing file path),
  2) **raw JSON string**, 3) **object** (hashtable/PSCustomObject/array — passed through
  unchanged). A string that is neither an existing path nor valid JSON is a clean error
  (`-Mapping is neither an existing file nor valid JSON`) that does not reveal the content.

- The mapping is normalized and validated once per run via `Resolve-Mapping` — invalid
  entries (unknown keys, multiple source keys, invalid `dateFormat`, empty `concat`, …)
  abort the run **before the first PDF is written**. Afterwards the field names are checked
  against the template (`Get-PdfFieldNames`); unknown fields are likewise an error before
  the first write.

- The mapping is **declarative** — it is never evaluated (no `"code"` key, no
  `Invoke-Expression`). Per-row logic belongs to the calling program, which passes it on
  as a derived `-Data` object or via `-Variables`.

## Step by step: the first mapping

1. Read the field names of the template:

   ```powershell
   . ./functions/Import-iText.ps1
   . ./functions/Get-PdfFieldNames.ps1
   Import-iText | Out-Null
   Get-PdfFieldNames -Path ./test/pdf-templates/test.pdf
   # Kombinationsfeld 1, Markierfeld 1, Markierfeld 2, Textfeld 1, Textfeld 2
   ```

2. Note the column names of the data source — CSV: header row (first non-empty row, e.g.
   `LangerText;MarkierungHier;MarkierungDa;ComicText;Auswahl` in
   `test/test-data/data.csv`); XLSX: first row of the first worksheet.

3. Write the mapping — for simple cases the short form (string = column name) is enough,
   see `test/test-mapping/mapping.json`:

   ```json
   {
       "Textfeld 1": "LangerText",
       "Markierfeld 1": "MarkierungHier",
       "Markierfeld 2": "MarkierungDa",
       "Textfeld 2": "ComicText",
       "Kombinationsfeld 1": "Auswahl"
   }
   ```

4. Start the run:

   ```powershell
   pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data test/test-data/data.csv `
       -Mapping test/test-mapping/mapping.json -OutputDir out
   # writes out/test_filled_1.pdf, exit code 0
   ```

The rules for this — every mapped field must exist in the template, missing columns abort
the run, unmapped fields stay empty, empty cells become `''` — are collected in the section
[Constraints and validation rules](#constraints-and-validation-rules).

## Mapping and data as PowerShell objects

Instead of files, `-Mapping`, `-Data` and `-Variables` can be passed directly as objects —
practical when the calling script already has the values in memory. **Object inputs work
when `FillPdf.ps1` is called in the same process** (ADR 0006: in-process execution), e.g. via
`& ./FillPdf.ps1 …` from a calling script or an interactive session. On the command line of
a *new* process (`pwsh -File …`) objects cannot be passed — use a JSON string there
(`-Mapping ($mapping | ConvertTo-Json -Depth 10 -Compress)`) or a file path. This example
runs against `test/pdf-templates/test.pdf` and produces `out/Mustermann_Max-001.pdf` and
`out/Mustermann_Erika-002.pdf` (cf. `test/test-mapping/mapping_filename.json`):

```powershell
$rows = @(
    [pscustomobject]@{ Nachname = 'Mustermann'; Vorname = 'Max' }
    [pscustomobject]@{ Nachname = 'Mustermann'; Vorname = 'Erika' }
)

$mapping = [ordered]@{
    '_fileName'  = @{
        concat    = @('Nachname', @{ value = '_' }, 'Vorname', @{ value = '-' },
                       @{ counter = @{ start = 1; pad = 3 } })
        separator = ''
    }
    'Textfeld 1' = 'Nachname'
    'Textfeld 2' = 'Vorname'
}

& ./FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data $rows -Mapping $mapping -OutputDir out
```

A second example with `-Variables`, `concat`, `dateFormat` and `map` (again against
`test/pdf-templates/test.pdf`):

```powershell
$rows = @(
    [pscustomobject]@{
        LangerText = 'Ada'; ComicText = 'Lovelace'
        AusgDatum = [datetime]'2026-11-27'
        MarkierungHier = 'ja'
        Auswahl = '2'
    }
)

$mapping = [ordered]@{
    'Textfeld 1'         = @{ concat = @('LangerText', 'ComicText'); separator = ' ' }
    'Textfeld 2'         = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' }
    'Markierfeld 1'      = @{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } }
    'Markierfeld 2'      = @{ variable = 'Mark2' }
    'Kombinationsfeld 1' = @{ column = 'Auswahl'; map = @{ '1' = 'Eintrag1'; '2' = 'Eintrag2'; '3' = 'Eintrag3' } }
}

& ./FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data $rows -Mapping $mapping `
    -Variables @{ Mark2 = '/Off' } -OutputDir out -NoFlatten
# reads back as: Textfeld 1 = 'Ada Lovelace', Textfeld 2 = '27.11.2026',
# Markierfeld 1 = 'Yes', Markierfeld 2 = 'Off', Kombinationsfeld 1 = 'Eintrag2'
```

Notes on object inputs:

- **Copy field names exactly**: `Get-PdfFieldNames` returns the names as the template
  reports them. Hashtable keys in PowerShell are case-insensitive — take the spelling from
  the template 1:1 so mapping and field reliably match.
- `-Data` as an object: an array of row objects or a single object (= exactly one row);
  hashtable rows are internally cast to `[pscustomobject]`. An empty array (`@()` or `'[]'`
  as JSON) writes 0 PDFs (“Done: 0”); for CSV/XLSX files an empty row set is an error.
- JSON-string inputs: ISO date strings are re-hydrated to `DateTime` during parsing —
  `dateFormat` therefore also applies to JSON-string inputs.
- `-EncodingName` only applies to CSV file paths; for XLSX and object inputs the parameter
  has no effect.
- `-Variables` as object, JSON string or path: per-run values for entries with the source
  `{ "variable": "…" }`.

## Extended entries (ADR 0007)

Each mapping value is either a string (column name — short form, backwards compatible) or
an object with **exactly one** source key and optional modifiers:

| Key | Kind | JSON | PowerShell | Meaning |
|-----|------|------|------------|---------|
| `column` | source | `{ "column": "AusgDatum" }` | `@{ column = 'AusgDatum' }` | a value of the data row |
| `variable` | source | `{ "variable": "SchoolName" }` | `@{ variable = 'SchoolName' }` | a per-run value from `-Variables` |
| `env` | source | `{ "env": "DISTRICT" }` | `@{ env = 'DISTRICT' }` | a process environment variable |
| `value` | source | `{ "value": "Grundschule" }` | `@{ value = 'Grundschule' }` | a literal from the mapping |
| `concat` | source | `{ "concat": ["Vorname", "Nachname"], "separator": " " }` | `@{ concat = @('Vorname', 'Nachname'); separator = ' ' }` | composed value; each element is a string (column short form) or an object with exactly one of the source keys `column`/`variable`/`env`/`value`/`counter` (no nested `concat`) |
| `counter` | source | `{ "counter": { "start": 1, "pad": 3 } }` | `@{ counter = @{ start = 1; pad = 3 } }` | row counter — details in the next section |
| `dateFormat` | modifier | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | `@{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' }` | format for date-typed values (invariant culture) — strings from CSV stay unchanged |
| `separator` | modifier | `{ "concat": […], "separator": "\|" }` | `@{ concat = …; separator = '\|' }` | separator of the `concat` parts, default a space (also `""`) |
| `map` | modifier | `{ "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }` | `@{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } }` | strict, case-sensitive exact translation of the resolved value (PDF name notation for `/Btn`, export values for `/Ch`); composed keys via `concat` + `separator`, e.g. `"7a\|2"` |

JSON example (excerpt from `test/test-mapping/template_mapping_extended.json`):

```json
{
    "Vorname/n Name": { "concat": ["Vorname", "Name"], "separator": " " },
    "Datum":          { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" },
    "Arbeits- und Sozialverhalten": {
        "column": "AuSAnl",
        "map": { "ja": "ja", "nein": "nein" }
    }
}
```

Flow per entry (in `ConvertTo-FieldMap`): resolve parts → `null` becomes `''` → format
date-typed parts with `dateFormat` (invariant culture), everything else as `[string]` →
join parts with `separator` → with `map`, strict lookup of the joined value (hit or error)
→ write into the field.

## Custom output file names: reserved `_fileName` key and `counter` (ADR 0009)

Without `_fileName` the output is named as before
`<template name>_filled_<row number>.pdf` (rows from 1, without header/empty rows). With
the reserved top-level key `_fileName` the mapping determines the name of each output file
per row. Its value is a **normal entry** (short form or object) and is extracted from the
mapping before field validation — it is never checked against the template's AcroForm
fields. Example (`test/test-mapping/mapping_filename.json`):

```json
{
    "_fileName": {
        "concat": [
            { "column": "Nachname" },
            { "value": "_" },
            { "column": "Vorname" },
            { "value": "-" },
            { "counter": { "start": 1, "pad": 3 } }
        ],
        "separator": ""
    },
    "Textfeld 1": "Nachname",
    "Textfeld 2": "Vorname"
}
```

produces `Mustermann_Max-001.pdf`, `Mustermann_Erika-002.pdf`, … All `_fileName` parts
(column, value, counter) go through the same entry pipeline as field values — `concat`,
`separator`, `dateFormat` and `map` work in file names the same way.

**`counter`** is allowed in any entry (field values and `_fileName`, also as a `concat`
element). Value: an integer (`"counter": 5` → starts at 5) or an object
`{ "start": <int>, "pad": <int> }` (default `start = 1`, `pad = 0`; unknown keys are
rejected, `pad` must be `>= 0`). Resolved value = `start + row number − 1` (`FillPdf.ps1`
passes the 1-based row number); with `pad > 0` zero-padded to `pad` digits (`001`). Without
`start` the counter therefore begins at 1 and behaves like the previous row numbering.

**Security rules for the resolved name** — the name comes from data cells and is therefore
untrusted; before every write it is processed by `ConvertTo-SafeOutputPath`:

1. Sanitizing to **a single path segment** directly under `-OutputDir` (no
   subdirectories): leading/trailing spaces and dots are stripped; when splitting on `/`
   and `\`, a `..` segment becomes `_`; every character from the fixed Windows set of
   invalid file name characters (control characters 0-31 plus `: \ / * ? " < > \|`)
   is replaced with `_` — a fixed, platform-independent set (not
   `[System.IO.Path]::GetInvalidFileNameChars()`, which on Linux only lists `\0` and `/`),
   so a name sanitized on any OS is equally safe on Windows.
2. Reserved Windows device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1-9`, `LPT1-9` — also
   with an extension, e.g. `CON.pdf`) get a `_` appended.
3. Empty result → error.
4. Name part longer than 200 characters → error (no truncation; that could collide).
5. Extension normalization: a trailing `.pdf` extension (any casing) is removed, then
   exactly one `.pdf` is appended.
6. Containment (defense in depth, e.g. against NTFS alternate data streams): the path is
   joined under the resolved `-OutputDir`, made absolute and checked with
   `GetRelativePath`; a path that leaves the output directory is rejected.

**Collision and ambiguity**: if two rows of the same run resolve to the same output path,
the run aborts with exit code 1 (`row <n>: output file name collision …`) — within a run
nothing is ever overwritten; files from earlier runs are overwritten as before. A `counter`
in `_fileName` makes the names unique. If the template has a field literally named
`_fileName` and the mapping uses the reserved key, that is an error
(`ambiguous mapping key '_fileName' …`). Error messages name only the row number, never the
resolved name (which may contain PII); the success line on the console does print the
output path.

## Constraints and validation rules

These rules are enforced by `Resolve-Mapping` and `ConvertTo-FieldMap`. All mapping
structure errors fire **before the first PDF is written**; source errors (column/variable/
environment missing, `map` miss) fire when the affected row is resolved. Error messages
name only references (field, column, variable, environment variable names, row number),
never resolved values. The exact message texts are in the reference table
[README — Error cases](../README.md#error-cases).

- The mapping must be a non-empty object (PDF field name → entry); an empty mapping is an
  error.

- Each entry is a string (column short form) or an object; anything else is an error.

- An object entry contains **exactly one** source key (`column`, `variable`, `env`,
  `value`, `concat`, `counter`) — zero or several are an error. Unknown keys (also in
  `concat` elements) are rejected.

- `column`/`variable`/`env` must be non-empty strings; `concat` must be a non-empty array
  whose elements are strings or objects with exactly one of the source keys
  `column`/`variable`/`env`/`value`/`counter`.

- `counter` is an integer or an object with a subset of `start`/`pad` (both integers,
  `pad >= 0`).

- `dateFormat` and `map` on the same entry are not allowed. `dateFormat` must be a
  non-empty string and is validated with a probe immediately — an invalid format aborts
  before the first PDF. `dateFormat` only affects date-typed values
  (`DateTime`/`DateTimeOffset`, e.g. XLSX date cells or re-hydrated JSON data); strings
  from CSV stay unchanged.

- `separator` must be a string (default: a space, also `""`).

- `map` must be an object; the lookup is strict and case-sensitive (Ordinal). If the
  resolved value has no `map` entry, the run aborts.

- If a mapped source (column/variable/environment variable) is missing, the run aborts
  when resolving the affected row.

- `counter` needs the row number (`-RowIndex`); `FillPdf.ps1` always passes it. If
  `ConvertTo-FieldMap` is called directly without `-RowIndex` with a `counter` entry, the
  source throws an error naming the field.

- The reserved key `_fileName` is extracted before field validation; without the
  `-FileNameSpec` out parameter (internal) `_fileName` is an error. See the section above
  on sanitizing, collision and ambiguity.

- Field names in the mapping must exist in the template; fields without a mapping entry
  stay empty.

- Checkbox/radio fields expect PDF name notation (`/Yes`, `/Off`); for `/Btn` fields
  `Set-PdfFormFields` strips the leading slash. Which values are expected per field type:
  [PDF field types and expected values](pdf-field-types.md).

- The mapping is never evaluated: no `"code"` key, no `Invoke-Expression` — unknown keys
  are a validation error anyway.

## See also

- [ADR 0007 — extended mapping schema](adr/0007-extended-mapping-schema.md)
- [ADR 0009 — custom output file names via `_fileName` + `counter`](adr/0009-output-file-name-template.md)
- README: sections “Usage”, “Mapping”, “Output”, “Error cases”
- [PDF field types and the values iText expects](pdf-field-types.md)
- Ready-made mapping examples: `test/test-mapping/` (`mapping.json`,
  `template_mapping_extended.json`, `mapping_filename.json`)
- Function reference (comment-based help): `functions/Resolve-Mapping.ps1`,
  `functions/ConvertTo-FieldMap.ps1`, `functions/ConvertTo-SafeOutputPath.ps1`,
  `functions/Resolve-JsonInput.ps1`
