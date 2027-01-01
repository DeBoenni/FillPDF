# Graph Report - FillPDF  (2027-01-01)

## Corpus Check
- 32 files · ~0 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 52 nodes · 81 edges · 7 communities
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Data import #0 (CSV/XLSX → rows)
- Mapping #1 (column → PDF field)
- Decisions & analyses #2 (ADR / spec / plan / analysis)
- Mapping #3 (column → PDF field)
- Decisions & analyses #4 (ADR / spec / plan / analysis)
- Setup & validation #5
- PDF write via iText #6

## God Nodes (most connected - your core abstractions)
1. `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue` - 10 edges
2. `FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS / 7.7.1+ (ADR 0006, ADR 0012)` - 8 edges
3. `ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → ''` - 7 edges
4. `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows` - 6 edges
5. `iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument` - 6 edges
6. `row object — one PSObject per data row; column name = property name` - 5 edges
7. `Import-iText() — loads all itext*.dll from lib/ (best TFM per runtime) + AssemblyResolve fallback` - 5 edges
8. `ADR 0006 — supported runtime pinned to pwsh 7.6 LTS (.NET 10); runs execute in-process (pin superseded in part by ADR 0012)` - 5 edges
9. `ADR 0007 — extended mapping schema: column/variable/env/value/concat/counter + dateFormat/separator/map` - 5 edges
10. `ADR 0012 — supported runtime: pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+ (.NET 11.0.1+); exactly .NET 11.0.0 (pwsh 7.7.0) rejected at startup (supersedes the ADR 0006 pin in part)` - 5 edges

## Surprising Connections (you probably didn't know these)
- `test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)` --opened via PdfReader--> `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue`  [EXTRACTED]
  test/pdf-templates/test.pdf → functions/Set-PdfFormFields.ps1
- `Experiment 2026-12-15 — pwsh 7.7.1/.NET 11.0.1 verification (GREEN): 60/60 trigger probes, 30 read-back-verified in-process fills, 9 in-process Pester passes, zero NREs across 3 fresh processes` --diagnoses--> `iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument`  [EXTRACTED]
  docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md → functions/Set-PdfFormFields.ps1
- `data.csv — semicolon CSV; row 1: LangerText='ä ü ö é à hallööchen', MarkierungHier='/Yes', MarkierungDa='/Off', ComicText='Donald Duck', Auswahl='Eintrag2'` --carries cell values--> `row object — one PSObject per data row; column name = property name`  [EXTRACTED]
  test/test-data/data.csv → FillPdf.ps1
- `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)` --read by--> `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows`  [EXTRACTED]
  test/test-data/test_Notenzeugnis.xlsx → functions/Read-ExcelData.ps1
- `ADR 0003 — XLSX input via the external ImportExcel module (first worksheet, .xlsx only)` --decides--> `Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows`  [EXTRACTED]
  docs/adr/0003-add-xlsx-import-with-importexcel.md → functions/Read-ExcelData.ps1

## Import Cycles
- None detected.

## Communities (7 total, 0 thin omitted)

### Community 0 - "Data import #0 (CSV/XLSX → rows)"
Cohesion: 0.29
Nodes (10): ADR 0002 — input size cap deferred (untrusted inputs are not size-capped), ADR 0003 — XLSX input via the external ImportExcel module (first worksheet, .xlsx only), ADR 0008 — XLSX decompression cap deferred, test_Notenzeugnis.xlsx — Excel workbook (first worksheet only), format dispatch — switch on -Data extension: .csv → Import-SemicolonCsv, .xlsx → Read-ExcelData, else throw, Import-SemicolonCsv() — File.ReadAllLines(encoding) | ConvertFrom-Csv -Delimiter ';' → rows, Read-ExcelData() — ImportExcel\Import-Excel -Path … → first worksheet rows, row object — one PSObject per data row; column name = property name (+2 more)

### Community 1 - "Mapping #1 (column → PDF field)"
Cohesion: 0.36
Nodes (10): ADR 0009 — custom output file names via reserved mapping key _fileName + counter, ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → '', Plan output-file-name-template (implemented; merge held for human approval), fieldValues — [ordered] map PDF field → value, e.g. 'Textfeld 1' → 'ä ü ö é à hallööchen', form.FlattenFields() — merges field appearances into the page content (skipped with -NoFlatten), iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument, foreach ($row in $rows) — one output PDF per row, out/test_filled_1.pdf — one filled PDF per data row (<template>_filled_<row>.pdf) (+2 more)

### Community 2 - "Decisions & analyses #2 (ADR / spec / plan / analysis)"
Cohesion: 0.31
Nodes (9): ADR 0004 — per-run child-process isolation (superseded by ADR 0006), ADR 0006 — supported runtime pinned to pwsh 7.6 LTS (.NET 10); runs execute in-process (pin superseded in part by ADR 0012), ADR 0012 — supported runtime: pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+ (.NET 11.0.1+); exactly .NET 11.0.0 (pwsh 7.7.0) rejected at startup (supersedes the ADR 0006 pin in part), Experiment 2026-12-15 — pwsh 7.7.1/.NET 11.0.1 verification (GREEN): 60/60 trigger probes, 30 read-back-verified in-process fills, 9 in-process Pester passes, zero NREs across 3 fresh processes, Analysis ERROR_setvalue-nre — repeated SetValue NullReferenceException on .NET 11 (JIT miscompilation, not a FillPDF defect), Plan pwsh-771-supported-runtime (in progress on feature/pwsh-771-supported-runtime), FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS / 7.7.1+ (ADR 0006, ADR 0012), Spec pwsh-771-supported-runtime — relax the runtime pin after the green 2026-12-15 verification experiment (Accepted 2026-12-16) (+1 more)

### Community 3 - "Mapping #3 (column → PDF field)"
Cohesion: 0.33
Nodes (7): ADR 0007 — extended mapping schema: column/variable/env/value/concat/counter + dateFormat/separator/map, Plan date-format-parameter, Plan extended-mapping (completed), Get-PdfFieldNames() — sorted AcroForm field names of the template (read-only PdfDocument), Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column), test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1), mapping.json — PDF field → data column, e.g. "Textfeld 1" → "LangerText"

### Community 4 - "Decisions & analyses #4 (ADR / spec / plan / analysis)"
Cohesion: 0.29
Nodes (7): ADR 0010 — AI knowledge layers: one curated local graph + layered markdown docs; graphify-out ephemeral; drift enforced in the Pester suite, ADR 0011 — delegation workflow: child agents / TOML subagents vs. separate sessions; hook-enforced spawn + git guards, ADR 0014 — adopt vibe-stack 1.0.0 as the AI assistant system foundation: 71 skills, 6 personas, 7 bash hooks, bash config guard (supersedes the enforcement descriptions of ADR 0010/0011 in part), ADR 0015 — branching model: master = release line, dev = development, feature branches off dev (deliberate deviation from the trunk-based default), Plan ai-knowledge-layers (this extension of the graph is phase 3 of it), Spec ai-knowledge-layers-and-graphs — AI knowledge layers (Accepted 2026-12-14; recorded as ADR 0010), Spec delegation-workflow — subagents vs. sessions (Accepted 2026-12-14; recorded as ADR 0011)

### Community 5 - "Setup & validation #5"
Cohesion: 0.70
Nodes (5): ADR 0001 — vendored NuGet packages in lib/ loaded via Import-iText (sha512-verified .nupkg, AGPL v3), ADR 0013 — lib/ minimized to the 10 runtime-needed packages: duplicate versions, DLL-less placeholder packages and packages the pwsh 7 runtime itself provides are removed (safe on pwsh 7.6 and 7.7.1+), dot-source functions/*.ps1 — load the function library, Import-iText() — loads all itext*.dll from lib/ (best TFM per runtime) + AssemblyResolve fallback, lib/ — vendored iText 9.8.1.1 assemblies (itext.kernel, itext.forms, ...)

### Community 6 - "PDF write via iText #6"
Cohesion: 0.67
Nodes (4): ADR 0005 — repair negative first-Td baselines in /Ch appearance streams after SetValue, Analysis ERROR_choice-field-appearance-shift — /Ch appearance baseline shift after SetValue, Plan choice-field-appearance-repair (completed), Update-ChoiceFieldAppearances() — rewrites negative first-Td baseline in /Ch /AP /N streams (metric-centered, ADR 0005)

## Knowledge Gaps
- **10 isolated node(s):** `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)`, `ADR 0008 — XLSX decompression cap deferred`, `Spec delegation-workflow — subagents vs. sessions (Accepted 2026-12-14; recorded as ADR 0011)`, `ADR 0015 — branching model: master = release line, dev = development, feature branches off dev (deliberate deviation from the trunk-based default)`, `Plan pwsh-771-supported-runtime (in progress on feature/pwsh-771-supported-runtime)` (+5 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 10 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue` connect `Mapping #1 (column → PDF field)` to `Mapping #3 (column → PDF field)`, `PDF write via iText #6`?**
  _High betweenness centrality (0.053) - this node is a cross-community bridge._
- **Why does `FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS / 7.7.1+ (ADR 0006, ADR 0012)` connect `Decisions & analyses #2 (ADR / spec / plan / analysis)` to `Data import #0 (CSV/XLSX → rows)`, `Mapping #3 (column → PDF field)`, `Setup & validation #5`?**
  _High betweenness centrality (0.048) - this node is a cross-community bridge._
- **Why does `row object — one PSObject per data row; column name = property name` connect `Data import #0 (CSV/XLSX → rows)` to `Mapping #1 (column → PDF field)`?**
  _High betweenness centrality (0.038) - this node is a cross-community bridge._
- **What connects `test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)`, `ADR 0008 — XLSX decompression cap deferred`, `Spec delegation-workflow — subagents vs. sessions (Accepted 2026-12-14; recorded as ADR 0011)` to the rest of the system?**
  _10 weakly-connected nodes found - possible documentation gaps or missing edges._