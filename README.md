# FillPDF

A PowerShell module that fills PDF form fields with values from a CSV table
(Excel support is planned) using [iText](https://itextpdf.com/), producing one filled PDF per data
row while retaining every formatting setting of each form field (font, size,
color, alignment, etc.).

> **Status:** first draft — the module is under initial development
> (`FillPDF.ps1` dot-sources `functions/` and loads iText from `lib/` via
> `Import-iText`; the fill logic itself is still to come). Sections marked
> *(planned)* describe the intended interface.

## How it works

```
CSV file  (Excel support planned)
      │  one row per output document
      ▼
field mapping  (column name  →  PDF field name)
      │
      ▼
iText (AcroForm)  fills the fields of the template PDF
      │  field appearance stays as defined in the PDF
      ▼
output: one filled PDF per row
```

Because iText writes values into the existing AcroForm fields instead of
drawing new text, all formatting configured in the PDF template is preserved.

## Field mapping

The column names of the imported data usually do not match the field names in
the PDF document, so an explicit mapping is required. The mapping translates
each **PDF field name** to the **column name** in the data file.

The mapping is defined in a JSON file (e.g. `mapping.json`; JSON for now, other
formats may follow):

```json
{
  "FirstName":   "given_name",
  "LastName":    "family_name",
  "Street":      "address_street",
  "Zip":         "address_zip",
  "City":        "address_city",
  "InvoiceDate": "date",
  "Amount":      "total_net"
}
```

If a PDF field has no entry in the mapping, or a mapped column is missing from
a data row, the run fails with an error. Extra columns in the data file are
ignored.

## Project structure

| Path            | Purpose                                                        |
|-----------------|----------------------------------------------------------------|
| `FillPDF.ps1`   | Main entry script; dot-sources the functions and runs the fill |
| `functions/`    | Individual function files used by `FillPDF.ps1`                |
| `lib/`          | iText and other dependencies (NuGet packages)                  |
| `test/`         | Test scripts plus sample PDFs, CSV/Excel files                 |
| `logs/`         | Runtime logs (gitignored)                                      |
| `docs/`         | ADRs and other documentation                                   |
| `.vibe/`        | Skills, references and agent configurations for development   |

## Prerequisites

- PowerShell 7+
- iText assemblies restored into `lib/` (NuGet)

## Usage *(planned)*

```powershell
.\FillPDF.ps1 `
    -Template   .\test\template.pdf `
    -Data       .\test\customers.csv `
    -Mapping    .\mapping.json `
    -OutputDir  .\out
```

For every row in `customers.csv`, a PDF is created in `.\out` from
`template.pdf`, with the mapped fields filled from that row.

## Development

- Put reusable logic in `functions/` as one file per function; `FillPDF.ps1`
  dot-sources them.
- Keep test data (template PDFs, CSV/Excel samples, expected outputs) in
  `test/`.
- Runtime logs are written to `logs/` (already covered by `.gitignore`).
