# Build a focused, directed graphify graph of the FillPDF.ps1 pipeline:
# how a value from a data table (CSV/XLSX cell) ends up in a PDF AcroForm field.
# All nodes/edges are grounded in the repo sources (source_file points at real files).
import json
from pathlib import Path

from graphify.build import build_from_json
from graphify.cluster import cluster, score_all
from graphify.analyze import god_nodes, surprising_connections, suggest_questions
from graphify.report import generate
from graphify.export import to_json, to_html

ROOT = Path(__file__).resolve().parents[3]  # repo root: docs/graphs/fillpdf-pipeline -> up 3
OUT = Path(__file__).resolve().parent  # regenerate in place, next to this script
OUT.mkdir(parents=True, exist_ok=True)

def n(id, label, ftype, src, desc):
    return {"id": id, "label": label, "file_type": ftype,
            "source_file": str(ROOT / src), "description": desc}

def e(s, t, rel):
    return {"source": s, "target": t, "relation": rel,
            "confidence": "EXTRACTED", "confidence_score": 1.0}

nodes = [
    # ---- data artifacts (inputs / outputs) ----
    n("data_csv", "data.csv — semicolon CSV; row 1: LangerText='ä ü ö é à hallööchen', MarkierungHier='/Yes', MarkierungDa='/Off', ComicText='Donald Duck', Auswahl='Eintrag2'",
      "document", "test/test-data/data.csv", "Untrusted input data file; first non-empty line = column headers."),
    n("data_xlsx", "test_Notenzeugnis.xlsx — Excel workbook (first worksheet only)",
      "document", "test/test-data/test_Notenzeugnis.xlsx", "Alternative untrusted input format; read via ImportExcel."),
    n("mapping_json", 'mapping.json — PDF field → data column, e.g. "Textfeld 1" → "LangerText"',
      "document", "test/test-mapping/mapping.json", "JSON mapping translated by ConvertFrom-Json -AsHashtable into $fieldToColumn."),
    n("template_pdf", "test.pdf — AcroForm template (fields: Textfeld 1/2, Markierfeld 1/2, Kombinationsfeld 1)",
      "document", "test/pdf-templates/test.pdf", "PDF form template; never overwritten — filled copies go to OutputDir."),
    n("lib_itext", "lib/ — vendored iText 9.8.1.1 assemblies (itext.kernel, itext.forms, ...)",
      "code", "lib", "53 unpacked NuGet packages; loaded by Import-iText via Assembly.LoadFrom."),
    n("row_object", "row object — one PSObject per data row; column name = property name",
      "concept", "FillPdf.ps1", "Common contract of both readers: Import-SemicolonCsv and Read-ExcelData return one object per row."),
    n("field_map", "fieldValues — [ordered] map PDF field → value, e.g. 'Textfeld 1' → 'ä ü ö é à hallööchen'",
      "concept", "functions/ConvertTo-FieldMap.ps1", "Output of ConvertTo-FieldMap; passed to Set-PdfFormFields as -Data."),
    n("output_pdf", "out/test_filled_1.pdf — one filled PDF per data row (<template>_filled_<row>.pdf)",
      "concept", "FillPdf.ps1", "Result file written by PdfWriter; AcroForm flattened unless -NoFlatten."),

    # ---- pipeline steps / functions ----
    n("fillpdf", "FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); relaunches once in a child pwsh (FILLPDF_ISOLATED=1, ADR 0004)",
      "code", "FillPdf.ps1", "Validates inputs, loads functions + iText, then writes one PDF per data row."),
    n("validate_inputs", "input validation — Test-Path / Resolve-Path on -Template, -Data, -Mapping",
      "code", "FillPdf.ps1", "Untrusted paths resolved before use; missing files throw."),
    n("load_mapping", "Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column)",
      "code", "FillPdf.ps1", "Mapping keys are later validated against the template's real AcroForm fields."),
    n("dot_source", "dot-source functions/*.ps1 — load the function library",
      "code", "FillPdf.ps1", "Get-ChildItem functions/*.ps1 | ForEach-Object { . $_.FullName }."),
    n("import_itext", "Import-iText() — loads all itext*.dll from lib/ (best TFM per runtime) + AssemblyResolve fallback",
      "code", "functions/Import-iText.ps1", "Idempotent; must run before any iText type is used."),
    n("get_fieldnames", "Get-PdfFieldNames() — sorted AcroForm field names of the template (read-only PdfDocument)",
      "code", "functions/Get-PdfFieldNames.ps1", "Used up front so unknown mapping keys fail once, not per row."),
    n("dispatch", "format dispatch — switch on -Data extension: .csv → Import-SemicolonCsv, .xlsx → Read-ExcelData, else throw",
      "code", "FillPdf.ps1", "No content sniffing; -EncodingName applies to CSV only."),
    n("import_csv", "Import-SemicolonCsv() — File.ReadAllLines(encoding) | ConvertFrom-Csv -Delimiter ';' → rows",
      "code", "functions/Import-SemicolonCsv.ps1", "Registers CodePagesEncodingProvider for windows-1252 etc.; empty file throws."),
    n("read_excel", "Read-ExcelData() — ImportExcel\\Import-Excel -Path … → first worksheet rows",
      "code", "functions/Read-ExcelData.ps1", "Requires the external ImportExcel module; throws if not installed."),
    n("loop_rows", "foreach ($row in $rows) — one output PDF per row",
      "code", "FillPdf.ps1", "Row index drives the output name test_filled_<n>.pdf."),
    n("convert_map", "ConvertTo-FieldMap() — per mapping entry: $row.<column> → [string] value; missing column throws, null → ''",
      "code", "functions/ConvertTo-FieldMap.ps1", "THE step where a table cell becomes a PDF field value."),
    n("set_fields", "Set-PdfFormFields() — PdfDocument(PdfReader(template), PdfWriter(output)); GetAcroForm; validate keys; per field GetField(name); strip leading '/' for /Btn; SetValue",
      "code", "functions/Set-PdfFormFields.ps1", "Input PDF is never overwritten; writes only to OutputPath."),
    n("itext_setvalue", "iText: PdfFormField.SetValue(value) — value written into the AcroForm field of the open PdfDocument",
      "code", "functions/Set-PdfFormFields.ps1", "iText regenerates the field's appearance stream from the value."),
    n("repair_appearances", "Update-ChoiceFieldAppearances() — rewrites negative first-Td baseline in /Ch /AP /N streams (metric-centered, ADR 0005)",
      "code", "functions/Update-ChoiceFieldAppearances.ps1", "Runs after SetValue, before flattening; idempotent (guarded by y < 0)."),
    n("flatten", "form.FlattenFields() — merges field appearances into the page content (skipped with -NoFlatten)",
      "code", "functions/Set-PdfFormFields.ps1", "Default: output PDF is no longer an editable form."),
]

edges = [
    # orchestration in FillPdf.ps1
    e("fillpdf", "validate_inputs", "calls"),
    e("validate_inputs", "load_mapping", "then"),
    e("load_mapping", "mapping_json", "reads"),
    e("fillpdf", "dot_source", "loads"),
    e("dot_source", "import_itext", "then calls"),
    e("import_itext", "lib_itext", "loads DLLs from"),
    e("fillpdf", "get_fieldnames", "calls"),
    e("get_fieldnames", "template_pdf", "reads AcroForm of"),
    e("load_mapping", "get_fieldnames", "keys validated against (unknown fields throw)"),
    e("fillpdf", "dispatch", "routes on -Data extension"),
    e("dispatch", "import_csv", "routes .csv"),
    e("dispatch", "read_excel", "routes .xlsx"),
    e("data_csv", "import_csv", "parsed by"),
    e("data_xlsx", "read_excel", "read by"),
    e("import_csv", "row_object", "produces one PSObject per row"),
    e("read_excel", "row_object", "produces one PSObject per row"),
    e("row_object", "loop_rows", "iterated"),
    e("loop_rows", "convert_map", "calls per row (-Row -FieldToColumn)"),
    e("mapping_json", "convert_map", "supplies field→column lookup"),
    e("convert_map", "field_map", "produces (cell value → field value)"),
    e("loop_rows", "set_fields", "calls per row (-Data fieldValues -OutputPath)"),
    e("template_pdf", "set_fields", "opened via PdfReader"),
    e("set_fields", "get_fieldnames", "calls to validate -Data keys"),
    e("set_fields", "itext_setvalue", "calls per field: GetField(name).SetValue(value)"),
    e("set_fields", "repair_appearances", "calls after SetValue"),
    e("set_fields", "flatten", "calls unless -NoFlatten"),
    e("flatten", "output_pdf", "flattened page content written to"),
    e("set_fields", "output_pdf", "PdfWriter + doc.Close() write"),
    # the value flow itself: table cell → PDF field
    e("data_csv", "row_object", "carries cell values"),
    e("row_object", "convert_map", "carries cell value via column property"),
    e("convert_map", "itext_setvalue", "carries value: field_map[field] → SetValue"),
    e("field_map", "set_fields", "passed as -Data"),
    e("field_map", "itext_setvalue", "carries value into PDF field"),
    e("itext_setvalue", "output_pdf", "value persisted in written PDF"),
]

extraction = {"nodes": nodes, "edges": edges, "hyperedges": [],
              "input_tokens": 0, "output_tokens": 0}

G = build_from_json(extraction, directed=True, root=ROOT)
communities = cluster(G)
cohesion = score_all(G, communities)
gods = god_nodes(G)
surprises = surprising_connections(G, communities)
labels = {}
for cid, members in communities.items():
    mem = " ".join(members)
    if any(k in mem for k in ("data_csv", "data_xlsx", "import_csv", "read_excel", "dispatch", "row_object")):
        labels[cid] = f"Data import #{cid} (CSV/XLSX → rows)"
    elif any(k in mem for k in ("mapping_json", "load_mapping", "convert_map", "field_map")):
        labels[cid] = f"Mapping #{cid} (column → PDF field)"
    elif any(k in mem for k in ("set_fields", "itext_setvalue", "repair_appearances", "flatten", "output_pdf", "template_pdf")):
        labels[cid] = f"PDF write via iText #{cid}"
    elif any(k in mem for k in ("import_itext", "lib_itext", "dot_source", "get_fieldnames", "validate_inputs")):
        labels[cid] = f"Setup & validation #{cid}"
    else:
        labels[cid] = f"Orchestration #{cid}"
questions = suggest_questions(G, communities, labels)

wrote = to_json(G, communities, str(OUT / "graph.json"), community_labels=labels)
print("graph.json written:", wrote)

detection = {"total_files": 9, "total_words": 0, "skipped_sensitive": [],
             "files": {"code": [str(ROOT / f) for f in
                                ["FillPdf.ps1", "functions/ConvertTo-FieldMap.ps1", "functions/Get-PdfFieldNames.ps1",
                                 "functions/Import-iText.ps1", "functions/Import-SemicolonCsv.ps1",
                                 "functions/Read-ExcelData.ps1", "functions/Set-PdfFormFields.ps1",
                                 "functions/Update-ChoiceFieldAppearances.ps1", "test/test-mapping/mapping.json"]]}}
report = generate(G, communities, cohesion, labels, gods, surprises, detection,
                  {"input": 0, "output": 0}, str(ROOT), suggested_questions=questions)
(OUT / "GRAPH_REPORT.md").write_text(report, encoding="utf-8")
ok = to_html(G, communities, str(OUT / "graph.html"), community_labels=labels)
print("graph.html written:", ok)
(OUT / ".graphify_labels.json").write_text(json.dumps({str(k): v for k, v in labels.items()}, ensure_ascii=False), encoding="utf-8")
print(f"nodes={G.number_of_nodes()} edges={G.number_of_edges()} communities={len(communities)}")
print("labels:", labels)
