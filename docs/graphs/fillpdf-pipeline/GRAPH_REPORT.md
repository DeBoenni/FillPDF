# Graph Report - FillPDF  (2026-12-14)

## Corpus Check
- 27 files · ~0 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 44 nodes · 67 edges · 7 communities (6 shown, 1 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Data import #0 (CSV/XLSX → rows)
- Mapping #1 (column → PDF field)
- Mapping #2 (column → PDF field)
- Setup & validation #3
- PDF write via iText #4
- Decisions & analyses #5 (ADR / spec / plan / analysis)
- Decisions & analyses #6 (ADR / spec / plan / analysis)

## God Nodes (most connected - your core abstractions)
1. `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue` - 10 edges
2. `ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → ''` - 7 edges
3. `FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS (ADR 0006)` - 6 edges
4. `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows` - 6 edges
5. `row object — one PSObject per data row; column name = property name` - 5 edges
6. `iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument` - 5 edges
7. `ADR 0007 — extended mapping schema: column/variable/env/value/concat/counter + dateFormat/separator/map` - 5 edges
8. `out/test_filled_1.pdf — one filled PDF per data row (<template>_filled_<row>.pdf)` - 4 edges
9. `Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column)` - 4 edges
10. `Import-iText() — loads all itext*.dll from lib/ (best TFM per runtime) + AssemblyResolve fallback` - 4 edges

## Surprising Connections (you probably didn't know these)
- `data.csv — semicolon CSV; row 1: LangerText='ä ü ö é à hallööchen', MarkierungHier='/Yes', MarkierungDa='/Off', ComicText='Donald Duck', Auswahl='Eintrag2'` --carries cell values--> `row object — one PSObject per data row; column name = property name`  [EXTRACTED]
  test/test-data/data.csv → FillPdf.ps1
- `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)` --read by--> `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows`  [EXTRACTED]
  test/test-data/test_Notenzeugnis.xlsx → functions/Read-ExcelData.ps1
- `test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)` --opened via PdfReader--> `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue`  [EXTRACTED]
  test/pdf-templates/test.pdf → functions/Set-PdfFormFields.ps1
- `ADR 0003 — XLSX input via the external ImportExcel module (first worksheet, .xlsx only)` --decides--> `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows`  [EXTRACTED]
  docs/adr/0003-add-xlsx-import-with-importexcel.md → functions/Read-ExcelData.ps1
- `ADR 0004 — per-run child-process isolation (superseded by ADR 0006)` --affects--> `FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS (ADR 0006)`  [EXTRACTED]
  docs/adr/0004-isolate-fill-run-in-child-process.md → FillPdf.ps1

## Import Cycles
- None detected.

## Communities (7 total, 1 thin omitted)

### Community 0 - "Data import #0 (CSV/XLSX → rows)"
Cohesion: 0.29
Nodes (10): ADR 0002 — input size cap deferred (untrusted inputs are not size-capped), ADR 0003 — XLSX input via the external ImportExcel module (first worksheet, .xlsx only), ADR 0008 — XLSX decompression cap deferred, test_Notenzeugnis.xlsx — Excel workbook (first worksheet only), format dispatch — switch on -Data extension: .csv → Import-SemicolonCsv, .xlsx → Read-ExcelData, else throw, Import-SemicolonCsv() — File.ReadAllLines(encoding) | ConvertFrom-Csv -Delimiter ';' → rows, Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows, row object — one PSObject per data row; column name = property name (+2 more)

### Community 1 - "Mapping #1 (column → PDF field)"
Cohesion: 0.27
Nodes (10): ADR 0007 — extended mapping schema: column/variable/env/value/concat/counter + dateFormat/separator/map, ADR 0009 — custom output file names via reserved mapping key _fileName + counter, ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → '', Plan date-format-parameter, Plan extended-mapping (completed), Plan output-file-name-template (implemented; merge held for human approval), Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column), foreach ($row in $rows) — one output PDF per row (+2 more)

### Community 2 - "Mapping #2 (column → PDF field)"
Cohesion: 0.43
Nodes (8): Analysis ERROR_setvalue-nre — repeated SetValue NullReferenceException on .NET 11 (JIT miscompilation, not a FillPDF defect), fieldValues — [ordered] map PDF field → value, e.g. 'Textfeld 1' → 'ä ü ö é à hallööchen', form.FlattenFields() — merges field appearances into the page content (skipped with -NoFlatten), Get-PdfFieldNames() — sorted AcroForm field names of the template (read-only PdfDocument), iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument, out/test_filled_1.pdf — one filled PDF per data row (<template>_filled_<row>.pdf), Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue, test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)

### Community 3 - "Setup & validation #3"
Cohesion: 0.43
Nodes (7): ADR 0001 — vendored NuGet packages in lib/ loaded via Import-iText (sha512-verified .nupkg, AGPL v3), ADR 0004 — per-run child-process isolation (superseded by ADR 0006), ADR 0006 — supported runtime pinned to pwsh 7.6 LTS (.NET 10); runs execute in-process, dot-source functions/*.ps1 — load the function library, FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS (ADR 0006), Import-iText() — loads all itext*.dll from lib/ (best TFM per runtime) + AssemblyResolve fallback, lib/ — vendored iText 9.8.1.1 assemblies (itext.kernel, itext.forms, ...)

### Community 4 - "PDF write via iText #4"
Cohesion: 0.67
Nodes (4): ADR 0005 — repair negative first-Td baselines in /Ch appearance streams after SetValue, Analysis ERROR_choice-field-appearance-shift — /Ch appearance baseline shift after SetValue, Plan choice-field-appearance-repair (completed), Update-ChoiceFieldAppearances() — rewrites negative first-Td baseline in /Ch /AP /N streams (metric-centered, ADR 0005)

### Community 5 - "Decisions & analyses #5 (ADR / spec / plan / analysis)"
Cohesion: 0.67
Nodes (3): ADR 0010 — AI knowledge layers: one curated local graph + layered markdown docs; graphify-out ephemeral; drift enforced in the Pester suite, Plan ai-knowledge-layers (this extension of the graph is phase 3 of it), Spec ai-knowledge-layers-and-graphs — AI knowledge layers (Accepted 2026-12-14; recorded as ADR 0010)

## Knowledge Gaps
- **10 isolated node(s):** `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)`, `ADR 0008 — XLSX decompression cap deferred`, `Spec delegation-workflow — subagents vs. sessions (Accepted 2026-12-14; recorded as ADR 0011)`, `ADR 0010 — AI knowledge layers: one curated local graph + layered markdown docs; graphify-out ephemeral; drift enforced in the Pester suite`, `ADR 0011 — delegation workflow: child agents / TOML subagents vs. separate sessions; hook-enforced spawn + git guards` (+5 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 10 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue` connect `Mapping #2 (column → PDF field)` to `PDF write via iText #4`?**
  _High betweenness centrality (0.066) - this node is a cross-community bridge._
- **Why does `row object — one PSObject per data row; column name = property name` connect `Data import #0 (CSV/XLSX → rows)` to `Mapping #1 (column → PDF field)`?**
  _High betweenness centrality (0.048) - this node is a cross-community bridge._
- **Why does `ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → ''` connect `Mapping #1 (column → PDF field)` to `Mapping #2 (column → PDF field)`?**
  _High betweenness centrality (0.036) - this node is a cross-community bridge._
- **What connects `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)`, `ADR 0008 — XLSX decompression cap deferred`, `Spec delegation-workflow — subagents vs. sessions (Accepted 2026-12-14; recorded as ADR 0011)` to the rest of the system?**
  _10 weakly-connected nodes found - possible documentation gaps or missing edges._