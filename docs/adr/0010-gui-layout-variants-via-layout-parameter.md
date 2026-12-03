# ADR 0010: GUI layout variants via a `-Layout` parameter — one wiring contract for all layouts

## Status

Accepted — 2026-12-03 (branch `feature/gui`). Outcome of the comparison: **layout v3 won** — its
content is now the default `gui/FillPdfGui.xaml` (window title without the variant suffix), the
variant files `gui/FillPdfGui.v2.xaml` / `gui/FillPdfGui.v3.xaml` were removed (they remain in git
history), and the `-Layout` parameter plus the contract test stay in place for future variants.

## Context

After the first manual run on Windows (2026-12-03: `FillPdfGui.ps1` starts, the window opens),
the user reported that the button rows are crowded — especially the mapping group in the narrow
left column (5 buttons wrapping over two rows above the grid and the JSON box) and the table
toolbar (6 buttons + info text in one row, 4 more in the second row). The overall 3-column
layout itself was explicitly liked and stays.

The user asked to clean up the design and, where the best design is unclear, to provide
**multiple versions** to compare.

## Decision

**Layouts are interchangeable XAML files; the script wires against a fixed control-name contract.**

- `gui/FillPdfGui.ps1` takes a new optional parameter **`-Layout`** (default `FillPdfGui.xaml`):
  a bare `.xaml` file name directly in `gui/`. The `ValidatePattern` on the parameter rejects path
  separators, and the script re-checks with `Test-Path -LiteralPath` before reading, so no path can
  escape `gui/`. The STA self-relaunch forwards `-Layout`.
- Every layout must expose **exactly the same set of `x:Name` controls** (currently 49) plus the
  theme resource keys — that set is the contract the script wires via `FindName`. Enforced by
  `test/FillPdfGui.Tests.ps1`, which now iterates **all** `gui/*.xaml`: well-formed XML, identical
  `x:Name` set per layout == the `FindName` list in the ps1, every name referenced in the ps1, every
  named `Button`/`MenuItem` has an `Add_*` handler, theme keys == `$script:ThemeKeys`, ps1 parses
  clean (AST), and the `-Layout` parameter exists with the right default/validation/forwarding.
- Three variants are shipped to compare on Windows:
  | Layout | File | Idea |
  | --- | --- | --- |
  | v1 (default) | `gui/FillPdfGui.xaml` | current 3-column structure, decluttered: shorter button labels, table info moved into the group header, tooltips for the short ones |
  | v2 | `gui/FillPdfGui.v2.xaml` | mapping group in the left column with **Grid/JSON as tabs** — each editor gets the full column width/height |
  | v3 | `gui/FillPdfGui.v3.xaml` | **mapping moved to the right column** (flow renumbered 1 Vorlage / 2 Daten / 3 Tabelle / 4 Mapping / 5–6 Output+Run); column operations collapsed into a "Spalte ▾" menu in the table toolbar |

  Start e.g. with `pwsh -STA -File gui\FillPdfGui.ps1 -Layout FillPdfGui.v3.xaml`.

## Alternatives considered

| Alternative | Why rejected |
| --- | --- |
| Redesign only the default layout, ship one version | User explicitly asked for multiple versions to compare |
| Runtime-switchable layout inside one window (combo box in the menu) | More moving parts (re-parse + re-wire at runtime); comparing via separate starts is simpler and stateless |
| Free-form resizable splitters / docking | WPF needs a docking library (new dependency — against the no-new-package rule) or hand-rolled splitter logic; too much for a PoC |
| Renaming the column-op controls to neutral names in v3's menu | The contract requires identical names across layouts; reusing `BtnAddCol` etc. as MenuItem names keeps one contract (the test is name-based, element-type-agnostic) |

## Consequences

- Positive: layout iterations are pure XAML changes — no ps1 change needed as long as the contract
  holds, and the test fails loudly when a layout breaks it (orphan control, missing handler, missing
  theme key). Variants can be compared with one command each and deleted freely.
- Positive: headless verification covers all layouts — every `gui/*.xaml` is parsed via
  `XamlReader` in an STA process and all 49 `FindName` lookups are checked (2026-12-03: all 3
  layouts OK); the window interaction itself stays manual-on-Windows.
- Negative/limits: three files duplicate most of the XAML (accepted for a PoC so the user can
  compare; when one variant wins, the others should be deleted and the default kept). The `-Layout`
  parameter only accepts file names directly in `gui/` — deliberate, keeps the input surface small.
- Security: `-Layout` is validated as a bare file name (no path separators) and checked with
  `-LiteralPath` before reading; no new parsing of untrusted content, thin-shell rules unchanged.
