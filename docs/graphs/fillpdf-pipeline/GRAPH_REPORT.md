# Graph Report - FillPDF  (2026-11-28)

## Corpus Check
- 9 files · ~0 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 23 nodes · 34 edges · 5 communities
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Data import #0 (CSV/XLSX → rows)
- PDF write via iText #1
- Data import #2 (CSV/XLSX → rows)
- Mapping #3 (column → PDF field)
- Mapping #4 (column → PDF field)

## God Nodes (most connected - your core abstractions)
1. `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue` - 8 edges
2. `row object — one PSObject per data row; column name = property name` - 5 edges
3. `ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → ''` - 5 edges
4. `FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); relaunches once in a child pwsh (FILLPDF_ISOLATED=1, ADR 0004)` - 4 edges
5. `Get-PdfFieldNames() — sorted AcroForm field names of the template (read-only PdfDocument)` - 4 edges
6. `iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument` - 4 edges
7. `fieldValues — [ordered] map PDF field → value, e.g. 'Textfeld 1' → 'ä ü ö é à hallööchen'` - 3 edges
8. `out/test_filled_1.pdf — one filled PDF per data row (<template>_filled_<row>.pdf)` - 3 edges
9. `Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column)` - 3 edges
10. `format dispatch — switch on -Data extension: .csv → Import-SemicolonCsv, .xlsx → Read-ExcelData, else throw` - 3 edges

## Surprising Connections (you probably didn't know these)
- `data.csv — semicolon CSV; row 1: LangerText='ä ü ö é à hallööchen', MarkierungHier='/Yes', MarkierungDa='/Off', ComicText='Donald Duck', Auswahl='Eintrag2'` --carries cell values--> `row object — one PSObject per data row; column name = property name`  [EXTRACTED]
  test/test-data/data.csv → FillPdf.ps1
- `test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)` --opened via PdfReader--> `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue`  [EXTRACTED]
  test/pdf-templates/test.pdf → functions/Set-PdfFormFields.ps1
- `data.csv — semicolon CSV; row 1: LangerText='ä ü ö é à hallööchen', MarkierungHier='/Yes', MarkierungDa='/Off', ComicText='Donald Duck', Auswahl='Eintrag2'` --parsed by--> `Import-SemicolonCsv() — File.ReadAllLines(encoding) | ConvertFrom-Csv -Delimiter ';' → rows`  [EXTRACTED]
  test/test-data/data.csv → functions/Import-SemicolonCsv.ps1
- `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)` --read by--> `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows`  [EXTRACTED]
  test/test-data/test_Notenzeugnis.xlsx → functions/Read-ExcelData.ps1
- `mapping.json — PDF field → data column, e.g. "Textfeld 1" → "LangerText"` --supplies field→column lookup--> `ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → ''`  [EXTRACTED]
  test/test-mapping/mapping.json → functions/ConvertTo-FieldMap.ps1

## Import Cycles
- None detected.

## Communities (5 total, 0 thin omitted)

### Community 0 - "Data import #0 (CSV/XLSX → rows)"
Cohesion: 0.29
Nodes (7): test_Notenzeugnis.xlsx — Excel workbook (first worksheet only), format dispatch — switch on -Data extension: .csv → Import-SemicolonCsv, .xlsx → Read-ExcelData, else throw, dot-source functions/*.ps1 — load the function library, FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); relaunches once in a child pwsh (FILLPDF_ISOLATED=1, ADR 0004), Import-iText() — loads all itext*.dll from lib/ (best TFM per runtime) + AssemblyResolve fallback, lib/ — vendored iText 9.8.1.1 assemblies (itext.kernel, itext.forms, ...), Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows

### Community 1 - "PDF write via iText #1"
Cohesion: 0.47
Nodes (6): form.FlattenFields() — merges field appearances into the page content (skipped with -NoFlatten), Get-PdfFieldNames() — sorted AcroForm field names of the template (read-only PdfDocument), out/test_filled_1.pdf — one filled PDF per data row (<template>_filled_<row>.pdf), Update-ChoiceFieldAppearances() — rewrites negative first-Td baseline in /Ch /AP /N streams (metric-centered, ADR 0005), Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue, test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)

### Community 2 - "Data import #2 (CSV/XLSX → rows)"
Cohesion: 0.67
Nodes (4): Import-SemicolonCsv() — File.ReadAllLines(encoding) | ConvertFrom-Csv -Delimiter ';' → rows, foreach ($row in $rows) — one output PDF per row, row object — one PSObject per data row; column name = property name, data.csv — semicolon CSV; row 1: LangerText='ä ü ö é à hallööchen', MarkierungHier='/Yes', MarkierungDa='/Off', ComicText='Donald Duck', Auswahl='Eintrag2'

### Community 3 - "Mapping #3 (column → PDF field)"
Cohesion: 1.00
Nodes (3): ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → '', fieldValues — [ordered] map PDF field → value, e.g. 'Textfeld 1' → 'ä ü ö é à hallööchen', iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument

### Community 4 - "Mapping #4 (column → PDF field)"
Cohesion: 0.67
Nodes (3): Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column), mapping.json — PDF field → data column, e.g. "Textfeld 1" → "LangerText", input validation — Test-Path / Resolve-Path on -Template, -Data, -Mapping

## Knowledge Gaps
- **2 isolated node(s):** `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)`, `Update-ChoiceFieldAppearances() — rewrites negative first-Td baseline in /Ch /AP /N streams (metric-centered, ADR 0005)`
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 3 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue` connect `PDF write via iText #1` to `Mapping #3 (column → PDF field)`?**
  _High betweenness centrality (0.136) - this node is a cross-community bridge._
- **Why does `row object — one PSObject per data row; column name = property name` connect `Data import #2 (CSV/XLSX → rows)` to `Mapping #3 (column → PDF field)`?**
  _High betweenness centrality (0.113) - this node is a cross-community bridge._
- **Why does `foreach ($row in $rows) — one output PDF per row` connect `Data import #2 (CSV/XLSX → rows)` to `PDF write via iText #1`, `Mapping #3 (column → PDF field)`?**
  _High betweenness centrality (0.071) - this node is a cross-community bridge._
- **What connects `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)`, `Update-ChoiceFieldAppearances() — rewrites negative first-Td baseline in /Ch /AP /N streams (metric-centered, ADR 0005)` to the rest of the system?**
  _2 weakly-connected nodes found - possible documentation gaps or missing edges._