# Implementation Plan: GUI proof of concept (WPF) — design + PoC for FillPDF

## Status

**In progress — 2026-12-03.** Branch `vibe/gui-poc-1e271f` cut off `master` @ `71e192e` and was
merged; the PoC continues on branch `feature/gui`. Design locked in
[ADR 0008](../adr/0008-gui-design-and-wpf-poc.md) and extended by
[ADR 0009](../adr/0009-gui-extension-manual-table-mapping-editor-themes.md) (manual table creation,
structured mapping editor, menu bar with themes/About, missing wiring) and
[ADR 0010](../adr/0010-gui-layout-variants-via-layout-parameter.md) (layout variants via `-Layout`;
**v3 is the default** — mapping in the right column, flow 1 Vorlage / 2 Daten / 3 Tabelle /
4 Mapping / 5–6 Output+Run).

**Stand 2026-12-03 (feature/gui):** PoC + extension + layout are implemented and headless-verified —
Pester 5.7.1 full suite green (148 passed / 0 failed incl. the WPF-free wiring/contract test
`test/FillPdfGui.Tests.ps1`), smoke harness `test/test_FillPDF.ps1` exit 0, every `gui/*.xaml`
parses via `XamlReader` in an STA process with the full 49-control `FindName` contract resolving.
First manual run on Windows confirmed the window starts. Still open: the manual verification of
the operating logic on Windows (section "Verification" + the unchecked tasks below), then
ADR 0008/0009/0010 move from Proposed to Accepted.

This file is plan and task tracker in one: the checkboxes below are the only progress record.
To resume after a session break: read this section, find the first unchecked task.

## Overview

Side-project task (user request, 2026-11-30): a design and proof of concept for a GUI for
FillPDF. Requirements from the request: (1) suitable language/framework for a Windows tool,
(2) drag & drop or open-file dialog for the PDF template and for CSV/XLSX data, (3) a decision
on a table editor for manual/pasted data that gets written into the PDF, (4) a choosable
output directory, (5) optionally a preview / own PDF viewer for the created files.

Locked decisions (ADR 0008 — do not re-open while implementing):

- **Stack**: PowerShell 7 + WPF/XAML, `pwsh -STA -File gui/FillPdfGui.ps1`; no `.csproj`, no
  build, no new package. WPF needs the Windows Desktop runtime (in-box on Windows 11).
- **Architecture**: the GUI never loads iText in its own long-lived process (ADR 0004). Field
  names, data-file reads and the fill run all go to child pwsh processes; the contract is the
  existing CLI: paths in, console output + exit code out. Core (`FillPdf.ps1`, `functions/`)
  stays untouched.
- **Table editor: yes** — editable `DataGrid`, TSV paste from the clipboard, add/remove row.
  Unedited data file → original path as `-Data`; edited table → temporary semicolon CSV as
  `-Data`. Mapping: editable JSON box + auto-mapping from the template's field names.
- **Output directory**: text box + folder dialog, default `out\`, passed as `-OutputDir`.
- **Preview**: output file list + open in the system default viewer + template field list. No
  embedded PDF viewer in the PoC (WebView2 / vendored renderer deferred, needs a new ADR).

## Tasks

- [x] ADR 0008 — design decisions (stack, thin-shell architecture, table editor, preview)
  - `docs/adr/0008-gui-design-and-wpf-poc.md`
- [x] PoC layout — `gui/FillPdfGui.xaml`
  - drop zones + browse buttons for template (`.pdf`), data (`.csv`/`*.xlsx`), mapping (`.json`)
  - field-name list, editable `DataGrid` + toolbar (paste TSV, add/remove row, clear, table info)
  - mapping JSON editor box + auto-mapping button, CSV encoding box
  - output dir box + browse, `-NoFlatten` checkbox, run button, log pane, result `ListView`
    (open / show in Explorer / refresh), status bar
- [x] PoC logic — `gui/FillPdfGui.ps1`
  - STA guard (relaunch with `-STA`), WPF availability check with clean error
  - event wiring via `FindName` + `Add_*`; drag & drop with extension check (`DataFormats.FileDrop`)
  - child-pwsh helpers (field names, CSV/XLSX → JSON via `Import-SemicolonCsv`/`Read-ExcelData`)
  - run via `ProcessStartInfo.ArgumentList` → `FillPdf.ps1`, streamed log, exit code, disabled
    controls during run, kill child on window close, temp dir cleanup
- [x] Pure helper — `gui/functions/ConvertFrom-ClipboardTable.ps1`
  - TSV text → `Columns` + `Rows` (pscustomobjects); empty/duplicate headers → `Spalte_N`;
    missing cells → `''`; trailing empty lines dropped
- [x] Unit tests — `test/ConvertFrom-ClipboardTable.Tests.ps1` (Pester 5, runs without WPF)
- [x] Docs wiring — `docs/BACKLOG.md` entry (CLI & Bedienbarkeit, P2), `README.md` GUI section +
  project-structure row, `AGENTS.md` layout + conventions bullet
- [ ] Verification (manual, on Windows — see below), then ADR 0008 → Accepted

## Extension 2026-12-03 — feature/gui, decisions in ADR 0009

User request: manual table creation in the table view, manual mapping support in step with it
(design discussed, options in ADR 0009), title-bar area with About + Themes, and wiring of the
buttons/events still missing in the PoC (incl. the cell-edit dirty-flag bug: a cell edit after
loading a file never set `DataDirty`, so the edit was silently dropped at run time).\r

- [x] ADR 0009 — extension decisions (dialog + column toolbar, mapping grid + JSON raw view with\r
  explicit sync, menu bar under the title bar, Hell/Dunkel themes not persisted, wiring fixes)\r
- [x] Pure helpers in `gui/functions/` + Pester tests (red-green):\r
  - `ConvertFrom-ColumnList.ps1` — column names one per line → sanitized unique names\r
    (blank lines dropped, duplicates → `_2`; optional `-ExistingColumns`)\r
  - `ConvertTo-TableRows.ps1` — re-key row objects to a new column set (keep/drop/add,\r
    `-Rename` keeps values on rename)\r
  - `ConvertFrom-MappingJson.ps1` / `ConvertTo-MappingJson.ps1` — JSON box ↔ grid entries;\r
    extended (object) specs are preserved aside by the GUI, grid wins on conflicts\r
- [x] `test/FillPdfGui.Tests.ps1` — static guard, runs without WPF: XAML well-formed, every\r
  `x:Name` referenced in the ps1, FindName list == x:Name set, every named Button/MenuItem has\r
  an `Add_*` handler in the ps1, theme keys == XAML resource keys, ps1 parses clean (AST)\r
- [x] XAML `gui/FillPdfGui.xaml` — menu bar (Ansicht → Thema → Hell/Dunkel; Hilfe → Über),\r
  colors as window resource keys with `{DynamicResource}`, table toolbar (Neue Tabelle …,\r
  Spalte +/umbenennen/löschen + column combo, Tabelle als CSV speichern …), mapping grid +\r
  JSON → Grid / Grid → JSON + Mapping als JSON speichern …\r
- [x] Dialogs `gui/dialogs/` — `NewTableDialog.xaml`, `InputDialog.xaml`, `AboutDialog.xaml`\r
- [x] `gui/FillPdfGui.ps1` — Apply-Theme + menu wiring, About, new-table/column ops,\r
  mapping grid ↔ JSON sync (auto-mapping fills the grid, mapping file load syncs to grid),\r
  save buttons, missing wiring (`CellEditEnding` → DataDirty, TxtRunStatus, Ctrl+V / Entf)\r
- [x] Headless verification (2026-12-03): Pester 5.7.1 full suite in a fresh process\r
  (147 passed / 0 failed), smoke harness `test/test_FillPDF.ps1` exit 0, all 4 XAML files\r
  parse via `XamlReader` in an STA process and every FindName lookup succeeds, ps1 AST clean\r
- [ ] Manual Windows verification of the new UI (see below), then ADR 0008/0009 → Accepted:\r
  Neue Tabelle → Spalten definieren → Zeile + → Zellen editieren → Auto-Mapping → Grid → JSON\r
  → Lauf; Spalte umbenennen/löschen; JSON → Grid mit erweiterten Einträgen; Thema wechseln;\r
  Über-Dialog; Tabelle/Mapping speichern\r
\r
## Layout-Cleanup 2026-12-03 — feature/gui, ADR 0010 (User-Feedback nach dem ersten manuellen Start:\r
Buttons zu gedrängt; mehrere Versionen zum Vergleich)\r
\r
- [x] ADR 0010 — Layout-Varianten über `-Layout`-Parameter; ein x:Name-Steuerelementvertrag\r
  (49 Namen) für alle Layouts, per Test abgesichert\r
- [x] `gui/FillPdfGui.ps1` — `-Layout` (Default `FillPdfGui.xaml`, ValidatePattern + Test-Path,\r
  STA-Relaunch reicht es durch)\r
- [x] drei Layouts, alle mit identischem Vertrag:\r
  - `gui/FillPdfGui.xaml` (v1, Default): entschlackt — kürzere Buttonlabels, Tabellen-Info in\r
    der GroupBox-Header, Tooltips\r
  - `gui/FillPdfGui.v2.xaml` (v2): Mapping als Grid/JSON-Tabs in der linken Spalte\r
  - `gui/FillPdfGui.v3.xaml` (v3): Mapping in der rechten Spalte (Ablauf 1/2/3/4/5/6 neu\r
    nummeriert), Spalten-Operationen als „Spalte ▾“-Menü in der Tabellen-Toolbar\r
- [x] `test/FillPdfGui.Tests.ps1` erweitert: iteriert alle `gui/*.xaml` — XML wohlgeformt,\r
  x:Name-Menge je Layout == FindName-Liste, jeder Button/MenuItem mit Handler, Theme-Keys ==\r
  Resource-Keys, ps1 AST-clean, -Layout-Parameter vorhanden/validiert/weitergereicht\r
- [x] Headless (2026-12-03): alle 3 Layouts parsen via XamlReader (STA), je alle 49 FindName-\r
  Treffer und 11 Theme-Keys; Pester 5.7.1 Gesamtsuite grün\r
- [x] Layout-Vergleich entschieden (2026-12-03, User): **v3 gewinnt** — v3-Inhalt ist jetzt der\r
  Default in `gui/FillPdfGui.xaml` (Titel ohne Varianten-Zusatz), `FillPdfGui.v2.xaml`/`v3.xaml`\r
  sind entfernt (in der Git-Historie), `-Layout` + Vertragstest (`test/FillPdfGui.Tests.ps1`)\r
  bleiben für künftige Varianten; ADR 0010 auf Accepted\r
- [ ] Restliche manuelle Verifikation auf Windows (Abschnitt „Verification" + die neuen Schritte\r
  in der Erweiterung oben), dann ADR 0008/0009/0010 → Accepted\r

## Out of scope (recorded in ADR 0008, needs its own ADR when picked up)

- embedded own PDF viewer (WebView2/PDF.js or vendored renderer like ADR 0001)
- structured mapping editor (field → column grid) instead of the JSON text box — partially picked
  up by ADR 0009 (grid as primary editor, JSON box remains as raw/advanced view with explicit sync)
- passing edited rows as `-Data` JSON object / `FILLPDF_JSON_DATA` spill instead of temp CSV
- cell values with embedded line breaks (TSV paste and temp CSV both don't support them)
- automated UI tests

## Verification (manual, Windows + pwsh 7 — cannot run in this sandbox)

1. `pwsh -STA -File gui\FillPdfGui.ps1` starts the window (also test without `-STA`: the script
   must relaunch itself with `-STA`).
2. Drag `test/pdf-templates/test.pdf` onto the template zone (or browse) → field list shows
   `Kombinationsfeld 1`, `Markierfeld 1`, `Markierfeld 2`, `Textfeld 1`, `Textfeld 2`.
3. Drag `test/test-data/data.csv` onto the data zone → table shows 1 row × 5 columns; encoding
   box set to `utf-8`.
4. Auto-mapping → JSON box contains the five field→field entries; run with output dir `out` →
   log shows `Row 1: …` and `Done: 1 PDF(s)`, exit code 0, `out\test_filled_1.pdf` appears in the
   result list; "Öffnen" shows the filled PDF in the system viewer.
5. Edit a cell, add a row, paste TSV from Excel (header must match to append) → run writes
   one PDF per table row via the temp CSV.
6. Drop `test/test-mapping/mapping.json` → JSON box shows the file content; run works.
7. XLSX path: drop `test/test-data/test_Notenzeugnis.xlsx` (needs ImportExcel) with
   `test/test-mapping/mapping_Notenzeugnis.json` and the Notenzeugnis template → N PDFs.
8. Error paths: run without template / without mapping / with a mapping naming an unknown field
   → clean `Error: …` in the log pane, exit code 1, no partial state.
9. `Invoke-Pester -Path ./test` passes (incl. the new `ConvertFrom-ClipboardTable.Tests.ps1`);
   `pwsh -File test/test_FillPDF.ps1` still passes (core untouched).

## Decisions and human gates

- Human gate: manual verification on Windows (section above) before ADR 0008 moves from
  Proposed to Accepted and before this PR is marked ready for review.
- The GUI must stay a thin shell: any future feature that needs PDF parsing inside the GUI
  process re-opens ADR 0004 and is rejected by default.
