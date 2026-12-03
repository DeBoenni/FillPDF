# ADR 0009: GUI extension — manual table creation, structured mapping editor, menu bar with themes and About

## Status

Proposed — 2026-12-03 (branch `feature/gui`; extends ADR 0008 / `docs/plans/gui-poc/plan.md`).
Promote to Accepted together with ADR 0008 after the manual Windows verification.

## Context

User request (2026-12-03) to extend the GUI PoC (ADR 0008) on branch `feature/gui`:

1. The table view must support **creating a table from scratch** — define columns, add rows,
   type values into cells — not only loading a file or pasting TSV.
2. **Manual mapping** must be supported in step with manual table creation — the raw JSON box
   alone was to be discussed against design/workflow alternatives.
3. A **title-bar area with "About" and "Themes"** options.
4. Wire up the **buttons/events still missing** in the PoC state.

Review of the PoC found concrete gaps behind item 4: a cell edit in the `DataGrid` never set the
`DataDirty` flag, so editing one cell after loading a CSV was silently dropped at run time (the
original file path was passed as `-Data`); `TxtRunStatus` was declared in the XAML but never
written; there were no keyboard shortcuts.

Constraints unchanged from ADR 0008: thin shell (no iText in the GUI process, ADR 0004), no
build step, no new package, no network, inputs untrusted, core (`FillPdf.ps1`, `functions/`)
untouched, pure GUI helpers unit-tested without WPF.

## Decision

### 1. Manual table creation

- A **"Neue Tabelle …" dialog** (`gui/dialogs/NewTableDialog.xaml`) takes the column names,
  one per line (empty/duplicate names sanitized exactly like the TSV paste header:
  `Spalte_N`, `_2` suffixes — shared helper `ConvertFrom-ColumnList`), plus a checkbox to start
  with one empty row. It replaces the current table and marks it dirty.
- A **column toolbar** on the table view: **"Spalte +"** (name via input dialog),
  **"Spalte umbenennen"** and **"Spalte löschen"** (target chosen via a column combo box in the
  toolbar; delete asks for confirmation because the column's data is dropped). Add/rename/delete
  re-key all existing rows to the new column set via the pure helper `ConvertTo-TableRows`
  (kept names keep their values, new columns start empty, removed columns are dropped).
- **"Tabelle als CSV speichern …"** writes the current table as semicolon CSV (UTF-8, same
  encoding as the temp CSV handed to the core) via `SaveFileDialog`; afterwards the saved file
  becomes the (unedited) data path, so a run passes it 1:1 as `-Data`.

### 2. Manual mapping: structured editor + JSON raw view (both, with explicit sync)

- The mapping group gets a **mapping grid** (`DataGrid`): one row per simple mapping entry —
  PDF field (combo box fed from the template's field names) → data column (combo box fed from
  the table's columns) — with add/remove row. This is the primary editor for the common
  field→column case and pairs with manually created tables (name columns like the fields, then
  "Auto-Mapping" fills the grid).
- The existing **JSON text box stays as the raw/advanced view**. Two explicit buttons sync:
  **"JSON → Grid"** parses the box (`ConvertFrom-MappingJson`): string values become grid rows;
  object values (extended specs: `variable`/`env`/`value`/`concat` + `dateFormat`/`separator`/`map`,
  ADR 0007) are kept aside and shown as a count ("N erweiterte Einträge — nur im JSON
  bearbeitbar"); **"Grid → JSON"** (`ConvertTo-MappingJson`) merges grid rows (string shorthand)
  with the preserved extended entries (grid wins on field conflicts) and writes the box.
  No implicit sync on every keystroke — explicit buttons keep one clear source of truth at a time
  and make the extended-entry merge rule deterministic.
- **"Mapping als JSON speichern …"** writes the current JSON box to a `.json` file.
- Auto-mapping now fills the **grid** (field → same-named column); "Grid → JSON" then produces
  the JSON for the run.
### 3. Menu bar (standard WPF menu under the title bar) with About and Themes

- A classic **menu bar** directly under the window title bar (not a custom `WindowStyle=None`
  title bar — more risk for little gain in a PoC): **"Ansicht → Thema → Hell / Dunkel"**
  (checkable items, mutual exclusion) and **"Hilfe → Über FillPDF-GUI …"** (About dialog,
  `gui/dialogs/AboutDialog.xaml`: PoC status, start command, ADR 0008/0009, thin-shell/ADR 0004
  note, AGPL/iText note, pwsh version).
- **Themes: Hell/Dunkel only, not persisted** (per user decision). All hardcoded colors in
  `FillPdfGui.xaml` move to **window resource keys** referenced via `{DynamicResource …}`;
  `Apply-Theme` just reassigns the brushes/colors of those keys on the window — no extra files,
  no settings file, nothing written outside temp dirs. Light is the default at every start.
### 4. Missing wiring in the PoC

- `DataGrid.CellEditEnding` sets `DataDirty` (fixes the silent-edit-loss bug) and updates the
  status line; `TxtRunStatus` is written on run start/validation failure/exit.
- Keyboard shortcuts on the window: **Ctrl+V** pastes TSV when focus is not in a text box,
  **Delete** removes the selected rows when focus is in the grid.
- A static guard test (`test/FillPdfGui.Tests.ps1`, runs without WPF) parses the XAML as XML and
  asserts: the XAML is well-formed, every `x:Name` in the XAML is referenced in
  `FillPdfGui.ps1`, the `FindName` list matches the `x:Name` set, and every named `Button`/`MenuItem`
  has a handler (`Add_Click`/`Add_Checked`…) in the script — so a control without a function
  fails the suite.
### Architecture rules unchanged

- Still a thin shell: all PDF work in child pwsh processes; the mapping JSON is only ever
  parsed by the core (the GUI parses it only to *display* the grid — parse errors are shown, never
  evaluated; no `Invoke-Expression` anywhere, ADR 0007 stays declarative).
- Pure helpers live in `gui/functions/` (`ConvertFrom-ColumnList`, `ConvertTo-TableRows`,
  `ConvertFrom-MappingJson`, `ConvertTo-MappingJson`) with Pester 5 tests in `test/`.
- Dialogs are small XAML files under `gui/dialogs/`, parsed at runtime like the main window.

## Alternatives considered

| Decision | Alternative | Why rejected |
| --- | --- | --- |
| Structured mapping grid + JSON box with explicit sync buttons | JSON box only, better auto-mapping | User asked to discuss; grid is the usable editor for manual tables, JSON stays for extended specs |
| Implicit two-way sync between grid and JSON | — | Two live editors with silent merge rules are a bug farm; explicit buttons keep one source of truth at a time |
| Menu bar under the title bar | Custom title bar (`WindowStyle=None`) | Custom chrome means rebuilding move/min/max/close; standard menu is the low-risk Windows convention |
| Themes Hell/Dunkel, not persisted | Persist in `%LOCALAPPDATA%`, or add "System" | User decision: keep the PoC stateless; no settings file, nothing written outside temp |
| New-table dialog with one-column-name-per-line | Full column-editor grid inside the dialog | The line list plus the column toolbar covers add/rename/delete afterwards; one mechanism, less code |

## Consequences

- Positive: manual workflows are now first-class — create a table from scratch (or load/paste),
  name columns like the PDF fields, auto-map into the grid, run; save table/mapping for reuse.
- Positive: the cell-edit dirty-flag fix removes a silent data-loss path; the static wiring test
  guards the "button without function" class.
- Negative/limits: themes are not remembered between starts (deliberate); extended mapping specs
  remain JSON-only (by design); still no embedded PDF viewer; still no automated UI tests —
  manual verification on Windows stays the gate (plan section "Verification").
- Security: unchanged threat model. The GUI still parses nothing untrusted beyond displaying it;
  mapping JSON is written to a temp file and validated by the core; saved CSV/JSON go through
  standard dialogs with `-LiteralPath`; temp dir still deleted after each run. No secrets, no PII
  in fixtures; AGPL obligations unchanged (no new library).
- Testing: the four new pure helpers and the XAML/ps1 wiring guard are covered by Pester 5 tests
  that run anywhere pwsh 7 exists; the window itself remains manual-verification-only.
