# FillPDF-Pipeline — Überblick

FillPDF füllt eine PDF-Formularvorlage (AcroForm) mit den Zeilen einer
Datendatei: Pro Datenzeile entsteht eine gefüllte PDF. Dieses Dokument ist der
schnelle Überblick; der interaktive Detail-Graph liegt in
[`graph.html`](graph.html) (im Browser öffnen, keine Server nötig).

## Ablauf

```mermaid
flowchart LR
    D["Datendatei<br/>CSV oder XLSX"] --> R["Zeilen lesen<br/>Import-SemicolonCsv bzw. Read-ExcelData"]
    R --> Z["ein Objekt pro Zeile<br/>Spalte = Eigenschaft"]
    M["Mapping.json<br/>PDF-Feld → Spalte"] --> C
    Z --> C["ConvertTo-FieldMap<br/>Spaltenwert → Feldwert"]
    C --> F["Feldwert-Map<br/>PDF-Feld → Wert"]
    T["PDF-Vorlage<br/>AcroForm"] --> S
    F --> S["Set-PdfFormFields<br/>PdfReader → PdfDocument → PdfWriter"]
    S --> V["iText SetValue<br/>Wert in das PDF-Feld schreiben"]
    V --> A["Update-ChoiceFieldAppearances<br/>Appearance reparieren"]
    A --> FL["FlattenFields<br/>Formular glätten"]
    FL --> O["Ausgabe-PDF<br/>eine Datei pro Zeile"]
```

1. `FillPdf.ps1` startet — einmalig in einem eigenen Kindprozess
   (läuft in-process auf pwsh 7.6 LTS, siehe ADR 0006) — und prüft die Eingaben
   (`-Template`, `-Data`, `-Mapping`).
2. Das Mapping wird geladen: JSON, PDF-Feldname → Spaltenname. Die Feldnamen
   werden gegen das AcroForm der Vorlage geprüft (`Get-PdfFieldNames`).
3. Funktionsbibliothek (`functions/*.ps1`) und iText (`lib/`) werden geladen.
4. Die Datendatei wird gelesen: `.csv` → `Import-SemicolonCsv`, `.xlsx` →
   `Read-ExcelData` (erstes Arbeitsblatt, via ImportExcel).
5. Pro Zeile: `ConvertTo-FieldMap` liest über das Mapping den Spaltenwert und
   baut die Feldwert-Map; `Set-PdfFormFields` schreibt jeden Wert per iText
   `SetValue` in das jeweilige PDF-Feld.
6. Danach werden Choice-Feld-Appearances repariert
   (`Update-ChoiceFieldAppearances`, ADR 0005) und das Formular geglättet
   (`FlattenFields`, außer `-NoFlatten`).
7. Ausgabe: `out/<Vorlagenname>_filled_<Zeilennummer>.pdf`.

**Kernfrage — wie kommt ein Tabellenwert in ein PDF-Feld?**
`Datendatei → Zeile → ConvertTo-FieldMap (Mapping: Feld → Spalte) → Feldwert-Map → Set-PdfFormFields → iText SetValue → Ausgabe-PDF`.

## Entscheidungs-Schicht („Warum") — ADR / Spec / Plan / Analyse

Neben der Pipeline enthält der Graph eine kuratierte zweite Schicht aus
`file_type: "decision"`-Knoten: ADR 0001–0009, die Accepted Specs, die Pläne unter
`docs/plans/` und die Incident-Analysen unter `docs/analyses/ERROR_*/` (jeder Knoten
mit `source_file` auf die echte Markdown-Datei). Kanten-Typen: `decides` (ADR → Code),
`implements` (Plan → Spec/ADR), `diagnoses` (Analyse → Code), `affects`,
`supersedes` (z. B. ADR 0006 → ADR 0004). Community-Label: „Decisions & analyses".
Abfrage-Beispiele (graphifyy-CLI, `uv tool install graphifyy`):

```
graphify query "which ADRs decide how Set-PdfFormFields works" --graph docs/graphs/fillpdf-pipeline/graph.json
graphify affected "Set-PdfFormFields" --relation decides --graph docs/graphs/fillpdf-pipeline/graph.json
```

## Dateien in diesem Verzeichnis

| Datei | Zweck |
|---|---|
| `README.md` | dieses Dokument — schneller Überblick |
| `graph.html` | interaktiver Graph der Pipeline (im Browser öffnen) |
| `graph.json` | Rohdaten des Graphen (gerichtet, Node-Link-JSON) |
| `GRAPH_REPORT.md` | Audit-Report des Graphen (Communities, zentrale Knoten) |
| `build_pipeline_graph.py` | Generator: kuratierte Knoten/Kanten + graphify-Aufruf — **Quellwahrheit des Graphen** |
| `sources.sha256` | Hashes der Quelldateien, aus denen die Kanten abgeleitet wurden — Drift-Erkennung |
| `.graphify_labels.json` | Community-Namen für den HTML-Renderer |

## Regenerieren (technisch)

Der Graph ist kuratiert: Knoten/Kanten stehen in `build_pipeline_graph.py`,
derived from den Quelldateien (jeder Knoten trägt `source_file`). Nach einer
Code-Änderung:

1. Geänderte Datei anhand von `sources.sha256` erkennen, Kanten in
   `build_pipeline_graph.py` gegen den neuen Code prüfen.
2. Neu bauen (Python mit `graphifyy` 0.9.55, z. B. `uv tool install graphifyy`; unter
   Windows `PYTHONUTF8=1` setzen — die Konsolenausgabe enthält `→` in den Labels):

   ```
   PYTHONUTF8=1 python docs/graphs/fillpdf-pipeline/build_pipeline_graph.py
   ```

   schreibt `graph.html`, `graph.json`, `GRAPH_REPORT.md`,
   `.graphify_labels.json` und `sources.sha256` neu in dieses Verzeichnis.
   Zweimal laufen lassen — `graph.json` muss byte-identisch sein. (Die
   `graphify`-CLI legt zusätzlich ein `cache/`-Verzeichnis daneben ab — gitignored.)
3. `sources.sha256` schreibt das Build-Skript seit dem CI-Fix selbst — mit
   zeilenenden-normalisierten Hashes (CRLF/CR werden vor dem Hashen zu LF
   vereinheitlicht), damit der Drift-Check auf jedem Checkout passt, egal wie
   `core.autocrlf` oder der Editor die Zeilenenden setzen. Erfasst werden alle
   `functions/*.ps1`, `FillPdf.ps1`, `docs/adr/*.md` plus die Fixtures, aus denen
   Knoten abgeleitet sind. Kein separates `sha256sum` mehr nötig.

   Drift wird in der Pester-Suite geprüft (`test/GraphDrift.Tests.ps1`: Hashes müssen
   zum Working Tree passen, jede Node-`source_file` muss existieren); manueller
   Pre-Commit-Check: `pwsh -NoProfile -File tools/Check-GraphDrift.ps1`.

Kein LLM, kein API-Key, kein Netzwerk nötig — der Rebuild ist deterministisch.
