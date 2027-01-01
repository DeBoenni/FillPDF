# Build a focused, directed graphify graph of the FillPDF.ps1 pipeline:
# how a value from a data table (CSV/XLSX cell) ends up in a PDF AcroForm field —
# plus the "why" layer: ADR / spec / plan / analysis nodes (file_type "decision")
# with decides/implements/diagnoses/affects/supersedes edges to the nodes they
# constrain (ADR 0010). All nodes/edges are grounded in the repo sources
# (source_file points at real files; test/GraphDrift.Tests.ps1 asserts they exist).
import json
import os
import hashlib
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
    n("fillpdf", "FillPdf.ps1 — entry point (-Template -Data -Mapping -OutputDir -EncodingName -NoFlatten); runs in-process on pwsh 7.6 LTS / 7.7.1+ (ADR 0006, ADR 0012)",
      "code", "FillPdf.ps1", "Validates inputs, checks the runtime, loads functions + iText, then writes one PDF per data row."),
    n("validate_inputs", "input validation — Test-Path / Resolve-Path on -Template, -Data, -Mapping",
      "code", "FillPdf.ps1", "Untrusted paths resolved before use; missing files throw."),
    n("load_mapping", "Get-Content mapping.json | ConvertFrom-Json -AsHashtable → $fieldToColumn (PDF field → column)",
      "code", "FillPdf.ps1", "Mapping keys are later validated against the template's real AcroForm fields."),
    n("dot_source", "dot-source functions/*.ps1 — load the function library",
      "code", "FillPdf.ps1", "Get-ChildItem functions/*.ps1 | ForEach-Object { . $_.FullName }."),
    n("test_runtime", "Test-SupportedRuntime() — rejects exactly .NET 11.0.0 (pwsh 7.7.0); .NET 10 (7.6 LTS) and .NET 11.0.1+ (7.7.1+) pass (ADR 0012)",
      "code", "functions/Test-SupportedRuntime.ps1", "Called in FillPdf.ps1 right after dot-sourcing the library, before iText; clean exit-1 error on the broken runtime."),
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

    # ---- the "why" layer: decisions, specs, plans, incident analyses (ADR 0010) ----
    n("adr_0001", "ADR 0001 — vendored NuGet packages in lib/ loaded via Import-iText (sha512-verified .nupkg, AGPL v3)",
      "decision", "docs/adr/0001-lib-nuget-vendoring-and-import.md", "Why lib/ is vendored unpacked and how the DLLs are loaded; BouncyCastle deliberately absent."),
    n("adr_0002", "ADR 0002 — input size cap deferred (untrusted inputs are not size-capped)",
      "decision", "docs/adr/0002-input-size-cap-deferred.md", "Records the conscious deferral of a size cap on untrusted PDFs/data files."),
    n("adr_0003", "ADR 0003 — XLSX input via the external ImportExcel module (first worksheet, .xlsx only)",
      "decision", "docs/adr/0003-add-xlsx-import-with-importexcel.md", "ImportExcel stays external; never auto-installed; CSV runs work without it."),
    n("adr_0004", "ADR 0004 — per-run child-process isolation (superseded by ADR 0006)",
      "decision", "docs/adr/0004-isolate-fill-run-in-child-process.md", "Temporary mitigation for the SetValue NRE; kept as the historical record."),
    n("adr_0005", "ADR 0005 — repair negative first-Td baselines in /Ch appearance streams after SetValue",
      "decision", "docs/adr/0005-repair-choice-field-appearance-baselines.md", "Metric-centered baseline rewrite in Update-ChoiceFieldAppearances; idempotent."),
    n("adr_0006", "ADR 0006 — supported runtime pinned to pwsh 7.6 LTS (.NET 10); runs execute in-process (pin superseded in part by ADR 0012)",
      "decision", "docs/adr/0006-pin-supported-runtime-to-pwsh-7-6-lts.md", "The .NET 11 JIT miscompilation does not occur on .NET 10; supersedes ADR 0004; in-process execution stands, the pin is relaxed by ADR 0012."),
    n("adr_0007", "ADR 0007 — extended mapping schema: column/variable/env/value/concat/counter + dateFormat/separator/map",
      "decision", "docs/adr/0007-extended-mapping-schema.md", "Declarative only — the mapping is never evaluated (no code property, no Invoke-Expression)."),
    n("adr_0008", "ADR 0008 — XLSX decompression cap deferred",
      "decision", "docs/adr/0008-xlsx-decompression-cap-deferred.md", "Zip-bomb risk of .xlsx recorded as a conscious deferral."),
    n("adr_0009", "ADR 0009 — custom output file names via reserved mapping key _fileName + counter",
      "decision", "docs/adr/0009-output-file-name-template.md", "Resolved per row, sanitized by ConvertTo-SafeOutputPath, within-run collisions are a hard error."),
    n("spec_output", "Spec output-file-name-template — custom output file names (Accepted 2026-12-08)",
      "decision", "docs/specs/output-file-name-template.md", "User story + locked answers behind ADR 0009."),
    n("spec_ai", "Spec ai-knowledge-layers-and-graphs — AI knowledge layers (Accepted 2026-12-14; recorded as ADR 0010)",
      "decision", "docs/specs/ai-knowledge-layers-and-graphs.md", "This graph + the layered markdown docs are the knowledge layer; Neo4j/cloud rejected."),
    n("spec_delegation", "Spec delegation-workflow — subagents vs. sessions (Accepted 2026-12-14; recorded as ADR 0011)",
      "decision", "docs/specs/delegation-workflow.md", "Who does the work; cross-linked with the ai-knowledge-layers spec."),
    n("adr_0010", "ADR 0010 — AI knowledge layers: one curated local graph + layered markdown docs; graphify-out ephemeral; drift enforced in the Pester suite",
      "decision", "docs/adr/0010-ai-knowledge-layers.md", "Decides the knowledge layer this graph is part of (E1–E9); query commands in docs/graphs/fillpdf-pipeline/README.md."),
    n("adr_0011", "ADR 0011 — delegation workflow: child agents / TOML subagents vs. separate sessions; hook-enforced spawn + git guards",
      "decision", "docs/adr/0011-delegation-workflow.md", "Who does the work (.vibe/agents + .vibe/hooks, guarded by test/vibe-config.tests.sh); what knowledge they load is ADR 0010."),
    n("adr_0012", "ADR 0012 — supported runtime: pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+ (.NET 11.0.1+); exactly .NET 11.0.0 (pwsh 7.7.0) rejected at startup (supersedes the ADR 0006 pin in part)",
      "decision", "docs/adr/0012-support-pwsh-771-net1101-plus.md", "Evidence: 2026-12-15 experiment on pwsh 7.7.1/.NET 11.0.1 was NRE-free (dotnet/runtime #137392 shipped in 11.0.1); in-process execution of ADR 0006 unchanged."),
    n("adr_0013", "ADR 0013 — lib/ minimized to the 10 runtime-needed packages: duplicate versions, DLL-less placeholder packages and packages the pwsh 7 runtime itself provides are removed (safe on pwsh 7.6 and 7.7.1+)",
      "decision", "docs/adr/0013-minimize-lib-to-runtime-needed-packages.md", "Refines ADR 0001's full-closure vendoring; verified by TPA analysis against pwsh 7.6.11/7.7.1 plus a green Pester suite on the minimized lib/."),
    n("adr_0014", "ADR 0014 — adopt vibe-stack 1.0.0 as the AI assistant system foundation: 71 skills, 6 personas, 7 bash hooks, bash config guard (supersedes the enforcement descriptions of ADR 0010/0011 in part)",
      "decision", "docs/adr/0014-adopt-vibe-stack-1-0-0.md", "Bash hook surface (.vibe/hooks/*.sh + lib.sh, jq), config guard moved to test/vibe-config.tests.sh; living docs updated 2026-12-27."),
    n("adr_0015", "ADR 0015 — branching model: master = release line, dev = development, feature branches off dev (deliberate deviation from the trunk-based default)",
      "decision", "docs/adr/0015-branching-model-master-dev-feature.md", "Chosen by the human during go-public planning 2027-01-01; AGENTS.md Git section updated; v1.0.0 will be tagged on master."),
    n("adr_0016", "ADR 0016 — keep ImportExcel external: do not vendor it into lib/ (the bundled EPPlus.dll is Polyform Noncommercial, not open source)",
      "decision", "docs/adr/0016-keep-importexcel-external.md", "Go-public decision 2027-01-01: vendoring ImportExcel would redistribute EPPlus under a noncommercial license and force an EPPlus license context in code; the README documents Install-Module ImportExcel as the XLSX-only prerequisite."),
    n("plan_gopublic", "Plan go-public — v1 scope decisions incl. branching model (ADR 0015) and ImportExcel licensing (ADR 0016)",
      "decision", "docs/plans/go-public/plan.md", "Task tracker for the go-public v1 (Tasks 1-10); records ADR 0015 (Task 1) and ADR 0016 (Task 10)."),
    n("spec_pwsh771", "Spec pwsh-771-supported-runtime — relax the runtime pin after the green 2026-12-15 verification experiment (Accepted 2026-12-16)",
      "decision", "docs/specs/pwsh-771-supported-runtime.md", "Locked answers behind ADR 0012."),
    n("plan_pwsh771", "Plan pwsh-771-supported-runtime (in progress on feature/pwsh-771-supported-runtime)",
      "decision", "docs/plans/pwsh-771-supported-runtime/plan.md", "Implements the pwsh-771 spec → ADR 0012."),
    n("analysis_771", "Experiment 2026-12-15 — pwsh 7.7.1/.NET 11.0.1 verification (GREEN): 60/60 trigger probes, 30 read-back-verified in-process fills, 9 in-process Pester passes, zero NREs across 3 fresh processes",
      "decision", "docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md", "Probe scripts under docs/analyses/ERROR_setvalue-nre/fillpdf-probe/2026-12-15-*; the empirical evidence for ADR 0012."),
    n("plan_choice", "Plan choice-field-appearance-repair (completed)",
      "decision", "docs/plans/choice-field-appearance-repair/plan.md", "Implements ADR 0005."),
    n("plan_dateformat", "Plan date-format-parameter",
      "decision", "docs/plans/date-format-parameter/plan.md", "dateFormat modifier of the ADR 0007 mapping schema."),
    n("plan_extended", "Plan extended-mapping (completed)",
      "decision", "docs/plans/extended-mapping/plan.md", "Implements ADR 0007."),
    n("plan_output", "Plan output-file-name-template (implemented; merge held for human approval)",
      "decision", "docs/plans/output-file-name-template/plan.md", "Implements the output-file-name spec / ADR 0009."),
    n("plan_ai", "Plan ai-knowledge-layers (this extension of the graph is phase 3 of it)",
      "decision", "docs/plans/ai-knowledge-layers/plan.md", "Implements the ai-knowledge-layers spec (E1–E9)."),
    n("analysis_nre", "Analysis ERROR_setvalue-nre — repeated SetValue NullReferenceException on .NET 11 (JIT miscompilation, not a FillPDF defect)",
      "decision", "docs/analyses/ERROR_setvalue-nre/2026-11-27-setvalue-nre.md", "With probe scripts under docs/analyses/ERROR_setvalue-nre/fillpdf-probe; led to ADR 0004/0006."),
    n("analysis_choice", "Analysis ERROR_choice-field-appearance-shift — /Ch appearance baseline shift after SetValue",
      "decision", "docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md", "With probe script under docs/analyses/ERROR_choice-field-appearance-shift/fillpdf-probe; led to ADR 0005."),
]

edges = [
    # orchestration in FillPdf.ps1
    e("fillpdf", "validate_inputs", "calls"),
    e("validate_inputs", "load_mapping", "then"),
    e("load_mapping", "mapping_json", "reads"),
    e("fillpdf", "dot_source", "loads"),
    e("fillpdf", "test_runtime", "calls after dot-sourcing, before iText"),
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

    # ---- the "why" layer: decisions/specs/plans/analyses -> the nodes they constrain ----
    e("adr_0001", "import_itext", "decides"),
    e("adr_0001", "lib_itext", "decides"),
    e("adr_0013", "import_itext", "decides"),
    e("adr_0013", "lib_itext", "decides"),
    e("adr_0013", "adr_0001", "refines"),
    e("adr_0002", "validate_inputs", "affects"),
    e("adr_0002", "import_csv", "affects"),
    e("adr_0002", "read_excel", "affects"),
    e("adr_0003", "read_excel", "decides"),
    e("adr_0003", "dispatch", "decides"),
    e("adr_0004", "fillpdf", "affects"),
    e("adr_0005", "repair_appearances", "decides"),
    e("adr_0005", "set_fields", "decides"),
    e("adr_0006", "fillpdf", "decides"),
    e("adr_0006", "import_itext", "decides"),
    e("adr_0006", "adr_0004", "supersedes"),
    e("adr_0012", "fillpdf", "decides"),
    e("adr_0012", "test_runtime", "decides"),
    e("adr_0012", "adr_0006", "supersedes"),
    e("adr_0014", "adr_0010", "supersedes"),
    e("adr_0014", "adr_0011", "supersedes"),
    e("adr_0015", "adr_0011", "extends"),
    e("adr_0016", "adr_0003", "refines"),
    e("plan_gopublic", "adr_0015", "implements"),
    e("plan_gopublic", "adr_0016", "implements"),
    e("spec_pwsh771", "adr_0012", "affects"),
    e("plan_pwsh771", "spec_pwsh771", "implements"),
    e("analysis_771", "adr_0012", "affects"),
    e("analysis_771", "itext_setvalue", "diagnoses"),
    e("adr_0007", "load_mapping", "decides"),
    e("adr_0007", "convert_map", "decides"),
    e("adr_0007", "mapping_json", "decides"),
    e("adr_0008", "read_excel", "affects"),
    e("adr_0009", "convert_map", "decides"),
    e("adr_0009", "loop_rows", "decides"),
    e("adr_0009", "output_pdf", "decides"),
    e("spec_output", "adr_0009", "affects"),
    e("spec_ai", "adr_0010", "affects"),
    e("spec_delegation", "adr_0011", "affects"),
    e("plan_output", "spec_output", "implements"),
    e("plan_extended", "adr_0007", "implements"),
    e("plan_dateformat", "adr_0007", "implements"),
    e("plan_choice", "adr_0005", "implements"),
    e("plan_ai", "spec_ai", "implements"),
    e("analysis_nre", "itext_setvalue", "diagnoses"),
    e("analysis_nre", "set_fields", "diagnoses"),
    e("analysis_nre", "adr_0006", "affects"),
    e("analysis_choice", "repair_appearances", "diagnoses"),
    e("analysis_choice", "adr_0005", "affects"),
]

_decision_srcs = {os.path.normcase(str(ROOT / node["source_file"]))
                  for node in nodes if node["file_type"] == "decision"}

extraction = {"nodes": nodes, "edges": edges, "hyperedges": [],
              "input_tokens": 0, "output_tokens": 0}

G = build_from_json(extraction, directed=True, root=ROOT)
# build_from_json normalizes unknown file_type values to "concept" and may rekey
# node ids (plan.md collisions); restore the declared "decision" type by source_file
# so graph.json stays self-describing (ADR 0010).
for _nid, _attrs in G.nodes(data=True):
    _sf = _attrs.get("source_file", "")
    if _sf and os.path.normcase(os.path.join(str(ROOT), _sf)) in _decision_srcs:
        _attrs["file_type"] = "decision"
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
    elif any(k in mem for k in ("import_itext", "lib_itext", "dot_source", "get_fieldnames", "validate_inputs", "fillpdf", "test_runtime")):
        labels[cid] = f"Setup & validation #{cid}"
    elif any(m.startswith(("adr_", "spec_", "plan_", "analysis_")) for m in members):
        labels[cid] = f"Decisions & analyses #{cid} (ADR / spec / plan / analysis)"
    else:
        labels[cid] = f"Orchestration #{cid}"
questions = suggest_questions(G, communities, labels)

wrote = to_json(G, communities, str(OUT / "graph.json"), community_labels=labels)
print("graph.json written:", wrote)

_code_files = ["FillPdf.ps1"] + sorted(str(p.relative_to(ROOT)) for p in (ROOT / "functions").glob("*.ps1"))
_doc_files = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "docs" / "adr").glob("*.md"))
_fixture_files = ["test/test-mapping/mapping.json", "test/test-data/data.csv",
                  "test/test-data/test_Notenzeugnis.xlsx", "test/pdf-templates/test.pdf"]
detection = {"total_files": len(_code_files) + len(_doc_files) + len(_fixture_files),
             "total_words": 0, "skipped_sensitive": [],
             "files": {"code": [str(ROOT / f) for f in _code_files],
                       "document": [str(ROOT / f) for f in _doc_files + _fixture_files]}}
report = generate(G, communities, cohesion, labels, gods, surprises, detection,
                  {"input": 0, "output": 0}, str(ROOT), suggested_questions=questions)
(OUT / "GRAPH_REPORT.md").write_text(report, encoding="utf-8")
ok = to_html(G, communities, str(OUT / "graph.html"), community_labels=labels)
print("graph.html written:", ok)
(OUT / ".graphify_labels.json").write_text(json.dumps({str(k): v for k, v in labels.items()}, ensure_ascii=False), encoding="utf-8")
print(f"nodes={G.number_of_nodes()} edges={G.number_of_edges()} communities={len(communities)}")
print("labels:", labels)

# Drift manifest: sha256 of every hashed source with CRLF/lone-CR normalized to LF
# at the byte level, so sources.sha256 matches on every checkout regardless of
# core.autocrlf / editor eol (regression fix for the platform-dependent raw-byte
# hashing that failed the drift test on the CI runners). Keep in sync with the
# normalization in test/GraphDrift.Tests.ps1 and tools/Check-GraphDrift.ps1.
def _normalized_sha256(path):
    data = Path(path).read_bytes().replace(b"\r\n", b"\n").replace(b"\r", b"\n")
    return hashlib.sha256(data).hexdigest()

_manifest_files = _code_files + _doc_files + _fixture_files
_manifest_lines = [f"{_normalized_sha256(ROOT / f)} *{Path(f).as_posix()}" for f in _manifest_files]
(OUT / "sources.sha256").write_text("\n".join(_manifest_lines) + "\n", encoding="utf-8")
print("sources.sha256 written:", len(_manifest_lines), "entries")
