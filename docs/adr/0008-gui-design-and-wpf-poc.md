# ADR 0008: GUI design and proof of concept — PowerShell 7 + WPF as a thin shell around the CLI core

## Status

Proposed — 2026-11-30 (PoC on branch `vibe/gui-poc-1e271f`; promote to Accepted after the
manual run on Windows described in `docs/plans/gui-poc/plan.md`)

## Context

- Side-project request (2026-11-30): design and proof of concept for a GUI for FillPDF, with
  these requirements:
  1. FillPDF targets Windows — pick a suitable language and framework.
  2. Drag & drop a PDF template, or pick it via an open-file dialog; same for CSV/XLSX data
     files (and, necessarily, for the mapping JSON).
  3. Evaluate whether the GUI should include a table editor to create data manually / paste
     from another source, whose rows get written into the PDF.
  4. The user must be able to choose the output directory.
  5. Possible addition: a file preview and an own PDF viewer for the created files in the
     output directory.
- Project constraints (AGENTS.md, ADR 0001/0004/0007): PowerShell 7, Windows, **no `.csproj`,
  no build step, no NuGet restore, no network access at runtime**; iText vendored in `lib/`;
  all inputs untrusted; and — critically — **iText must not be used inside a long-lived
  process** (ADR 0004: a .NET JIT miscompilation makes repeated layout calls throw
  NullReferenceExceptions; `FillPdf.ps1` self-isolates into a child pwsh for exactly this
  reason). A GUI is by definition a long-lived process.
- The core already accepts object/JSON input for `-Data`/`-Mapping`/`-Variables` (ADR 0007),
  which a GUI can use to hand over table rows without an intermediate file.

## Decision

### Technology stack

**PowerShell 7 + WPF (XAML), started with `pwsh -STA -File gui/FillPdfGui.ps1`.** One script
(`gui/FillPdfGui.ps1`) plus one XAML file (`gui/FillPdfGui.xaml`); no project file, no
compilation, no new package — consistent with the repo's "no build step, no network at
runtime" rule. WPF is the native Windows UI framework: drag & drop (`AllowDrop` + `Drop` with
`DataFormats.FileDrop`), an editable `DataGrid`, and file dialogs are built in.

Options evaluated:

| Option | Verdict | Why |
| --- | --- | --- |
| PowerShell 7 + WPF/XAML | **chosen** | Ships with the existing toolchain (pwsh 7 on Windows; WPF assemblies come from the Windows Desktop runtime — in-box on Windows 11, on Windows 10 via the .NET Desktop Runtime). No build, no new dependency, same language as the core, single-command start. Requires STA (`-STA`). |
| C# + WPF, compiled `.csproj` | rejected for the PoC | Most "production-ready", but introduces a second language, a build step and a second distributable artifact — against the repo's no-build-step convention. Remains the right choice if the GUI ever ships as a product (single-file exe, can reference `lib/*.dll` directly or keep shelling out to `FillPdf.ps1`). |
| C# + WinForms | rejected | Same build-step objection; weaker data binding/drag&drop than WPF. |
| Python + tkinter | rejected | Python is not part of Windows; `tkdnd` for drag & drop is not stdlib. |
| Electron / Tauri | rejected | Needs a Node toolchain and downloads at build time; far too heavy for a local single-user tool. |

### Architecture: the GUI is a thin shell, the core stays untouched

- The GUI **never loads iText in its own process** (ADR 0004). Everything that touches a PDF —
  reading the AcroForm field names, reading a data file into the table, and the fill run itself —
  is delegated to a **child pwsh process** (`pwsh -NoProfile -Command …` dot-sourcing the existing
  `functions/*.ps1`, or `pwsh -NoProfile -File FillPdf.ps1 …`).
- The contract between GUI and core is exactly the existing CLI contract: **file paths in,
  console output + exit code out**. All validation (template exists, mapping fields exist,
  columns exist, encoding) stays in `FillPdf.ps1`/`functions/*`; the GUI adds no evaluation of
  untrusted input (mapping JSON is only ever parsed by the core; the GUI just displays/edits
  its text).
- The fill run uses `ProcessStartInfo.ArgumentList` (no shell quoting issues), redirects
  stdout/stderr into a log pane via `OutputDataReceived`/`ErrorDataReceived` events marshalled
  through the WPF `Dispatcher`, and shows the exit code. Controls are disabled while a run is
  active; closing the window kills a running child.

### Requirement decisions

1. **Inputs (template PDF, data CSV/XLSX, mapping JSON)**: each input is a drop zone (WPF
   `Border` with `AllowDrop="True"`, extension-checked in `DragOver`/`Drop`) **plus** a browse
   button (`Microsoft.Win32.OpenFileDialog` with a matching filter). Dropping a template also
   reads its field names into a list pane (child process); dropping/browsing a data file loads
   its rows into the table editor; dropping/browsing a mapping file loads its JSON into an
   editable text box.
2. **Table editor: yes.** A WPF `DataGrid` bound to row objects: cells are directly editable,
   rows can be added/removed, and a "paste from clipboard" button imports TSV (what Excel puts
   on the clipboard) via `ConvertFrom-ClipboardTable` (`gui/functions/`, unit-tested in
   `test/`). Loading a dropped CSV/XLSX populates the grid through a child pwsh
   (`Import-SemicolonCsv`/`Read-ExcelData` → JSON), so files can be reviewed and corrected
   before filling. Data flow into the core:
   - data file loaded and **not edited** → the original file path is passed as `-Data`
     (preserves XLSX date-typed cells for `dateFormat`);
   - table edited (or no file, pure manual entry) → the grid is exported to a **temporary
     semicolon CSV (UTF-8)** in the system temp dir and that path is passed as `-Data`. This
     reuses the well-tested CSV path and avoids command-line length and encoding pitfalls;
     passing the rows as a JSON object instead (ADR 0007, `FILLPDF_JSON_DATA` spill) is the
     designed alternative for a later iteration. Temp dir is deleted after the run.
   - PoC limitation: cell values containing line breaks are not supported (neither TSV paste
     nor the temp CSV round-trip handle them).
   - Mapping editing in the PoC is the editable JSON text box plus an **auto-mapping** button
     that maps every template field to the same-named column (`Get-PdfFieldNames` via child
     process); a structured field→column grid is a future enhancement.
3. **Output directory**: text box + `FolderBrowserDialog` (WinForms, STA), default `out\`
   next to the repo root; passed as `-OutputDir`. `-NoFlatten` is exposed as a checkbox.
4. **Preview / viewer**: in the PoC the output directory is listed in a `ListView` (name,
   size, modified; refresh after each run) and files open in the **system default PDF viewer**
   (`Start-Process`), plus "show in Explorer" and a template **field-name list** as the preview
   of what will be filled. An **embedded own PDF viewer is deliberately not part of the PoC**:
   WPF has no built-in PDF renderer. Options when this is picked up (new ADR then):
   WebView2/PDF.js (extra runtime + package), or a vendored renderer (e.g. PDFium) under `lib/`
   following the ADR 0001 vendoring procedure. The legacy `WebBrowser` (IE) control is rejected
   (deprecated).

## Consequences

- Positive: the CLI core is completely untouched — same entry point, same tests, same exit
  codes; the GUI is a pure add-on under `gui/`. No new runtime dependency, no network, no build.
- Positive: process isolation (ADR 0004) is preserved by construction — the long-lived GUI
  process never loads iText; every PDF operation runs in a fresh child pwsh.
- Positive: the one pure GUI helper (`ConvertFrom-ClipboardTable`) is unit-testable without
  WPF (`test/ConvertFrom-ClipboardTable.Tests.ps1`).
- Negative/limits: Windows-only (fine — the tool targets Windows), STA required
  (`pwsh -STA -File gui/FillPdfGui.ps1`, the script relaunches itself with `-STA` if needed),
  WPF needs the Windows Desktop runtime (in-box on Windows 11; on Windows 10 install the .NET
  Desktop Runtime). No embedded PDF viewer yet; no structured mapping editor yet; TSV paste and
  the temp-CSV path do not support line breaks inside cell values.
- Security: unchanged threat model — the GUI adds no parsing/evaluation of untrusted content;
  mapping JSON text is only written to a temp file and handed to the core, which validates it.
  Temp files (data CSV, mapping JSON) live in the system temp dir and are deleted after the
  run. No secrets involved. AGPL obligations unchanged (no new library is linked).
- Testing: the GUI itself cannot run in CI (needs Windows + desktop); manual verification steps
  are listed in `docs/plans/gui-poc/plan.md`. The clipboard helper is covered by Pester tests
  that run anywhere pwsh 7 + Pester exist.
