# Analysis 2026-11-27: Choice-field text drawn below the widget box ("Auswahlfeld Halbjahr verschoben", BACKLOG „PDF-Verarbeitung", P0)

## Status

Investigation complete — root cause identified and verified. **No fix applied yet**; the
choice of fix direction is deliberately left open (see „Fix candidates").

## Problem

BACKLOG entry (`docs/BACKLOG.md`, „PDF-Verarbeitung"):
„Format ausgefüllter PDF-Felder — manchmal ist der Text in einem Auswahlfeld verschoben
[…] tritt im Dokument test_Notenzeugnis.pdf bei dem Feld Halbjahr auf."

Symptom: in the tool-filled output the value of the `Halbjahr` choice field visibly sits
lower than in a manually filled reference; it appears to sink into the bottom edge of the
small field box instead of being vertically centered.

## Evidence basis

Three files, compared at the level of the AcroForm dictionaries and the decoded
appearance/content streams (all dumps via the vendored iText, see appendix):

| File | Role | `Halbjahr` state |
| --- | --- | --- |
| `test/pdf-templates/test_Notenzeugnis.pdf` | empty template | `/Ch` choice field, `/V` = `1.`, shipped appearance has an **empty** `BT … ET` (no text drawn) |
| `out/test_Notenzeugnis_filled_25.pdf` (2026-11-27 20:17) | tool output, data row 25 (`HJ` = `2`), flattened | appearance baked in as form XObject `/Fm6` at `1 0 0 1 370.95 646.78 cm` |
| `out/test_Notenzeugnis_manuellAusgefüllt.pdf` (2026-11-27 20:20) | manually filled in a PDF editor, form kept | editor-generated appearance for `/V` = `2.` |

The two `out/` files are user-generated evidence from the backlog report, not committed
(`out/` is gitignored); the probe script in the appendix regenerates the tool side of the
comparison.

## Findings (verified)

The template defines `Halbjahr` as a `/Ch` choice field with
`/Opt` = `['  ', '1.', '2.']`, `/DA` = `/BerlinType-Regular 10.5 Tf 0 g`, widget
rectangle `[370.947 646.776 385.187 660.949]` = **14.24 × 14.17 pt**. Its `/Ff`
(4587522 = 0x460002) sets ISO bits 2 (`Edit`), 19 (`Multiselect`) and the reserved
bits 18/23 — **not** the `Combo` bit. The same contradictory `Edit`-without-`Combo`
flags sit on all four `/Ch` fields of this template *and* on the correctly placed
combobox of `test.pdf` (see the `/Ch` overview in the probe report), so the flags do
not separate working from broken placement — the widget height does (below).

The decisive text operators inside the two appearance streams:

```
filled_25 (iText, value "2"):                    manuellAusgefüllt (editor, value "2."):
BT                                              BT
  /F1 10.5 Tf        <- BerlinType-Regular       0 g 0 Tc 0 Tw 100 Tz 0 Tr
  1.5 -0.80591 Td    <- baseline BELOW box       /BerlinType-Regular 10.5 Tf
  (2)Tj                                          2 3.1805 Td         <- baseline inside box
ET                                                (2.)Tj
                                                ET
```

Quantified against the 14.17 pt box height:

| | filled_25 (iText) | manuell (editor reference) |
| --- | --- | --- |
| Baseline y | **−0.81 pt** | +3.18 pt |
| Text start x | 1.5 pt | 2.0 pt |
| Glyphs occupy | y 0 → 6.55 (bottom ~0.81 pt clipped by the widget rect) | y 3.18 → 10.53 (centered) |

The text is shifted **~3.99 pt downward** in a 14.17 pt box — about 28 % of the box
height — and the clip (`0 0 14.24 14.17 re W n`) cuts everything below y = 0.

Experiments that delimit the failure (all reproducible with `fillpdf-probe/probe.ps1`):

- **Value-independent:** `1.`, `2.`, `1`, `2` and `X` all land at the identical
  `1.5 -0.80591 Td`. It is not the data, and not the `2` vs. `2.` option mismatch.
- **Choice-field-specific:** the other three `/Ch` fields of the same template are
  affected identically — `Bezirk` (198.4 × 14.17 pt): `1.5 -0.80591 Td`, `Entscheidung`
  (337.8 × 14.174 pt): `1.5 -0.80488 Td`, `Fremdsprache` (143.5 × 14.173 pt):
  `1.5 -0.80588 Td`. Text fields are placed correctly
  (`Klasse` = `3a`: `22.08 4.21 Td` in a 56 × 17 pt box, `Datum`: `33.14 2.79 Td`).
- **Box-height-dependent — the „manchmal":** across the affected fields the baseline
  follows `height / 2 − K` with `K ≈ 7.892 pt` for BerlinType-Regular at 10.5 pt (the
  formula reproduces both observed baselines: 14.173 pt → −0.80591, 14.174 pt → −0.80488).
  Any `/Ch` widget **shorter than ~15.8 pt** gets a negative baseline. The combobox of
  `test.pdf` (`Kombinationsfeld 1`, 19.3 pt tall, 8 pt font) gets `+6.04` and renders fine.
- **Font resource is correct:** the appearance's `/F1` resolves to the template's embedded
  `BerlinType-Regular` (Type1, WinAnsiEncoding), size 10.5 as per `/DA`. Only the vertical
  placement is wrong.
- **Flattening is not the cause:** the identical shifted operators are present in an
  un-flattened reproduction (`-FlattenFields:$false`); `FlattenFields` only copies the
  appearance into the page content (`/Fm6`).
- **Multi-word values wrap** like a list cell: filling `2. Halbjahr` draws a second line at
  `1.5 -22.17 Td` — same layout family, not a separate defect.

## Root cause (verified)

iText 9.8.1.1 regenerates the appearance of `/Ch` fields on `SetValue()` and positions the
value line for choice fields such that a line box of roughly `2K ≈ 15.78 pt` (for
BerlinType-Regular 10.5 pt) is vertically centered in the widget; the baseline lands at
`height/2 − K`, i.e. **below the widget bottom edge for every affected widget in this
template** (all four are ~14.17 pt tall). A PDF editor centers the glyphs instead
(baseline +3.18 pt). The exact derivation of `K` inside iText's choice-field layout was
not pinned down; the empirical rule (`baseline = height/2 − K`, `K` font-metrics
dependent — 7.892 pt for BerlinType 10.5, 3.61 pt for the standard font at 8 pt in
`test.pdf`) fully describes the observed placements.

Not the data, not the value, not the font resource, not `FlattenFields`, and unrelated to
the `SetValue`-NRE JIT miscompilation (`ERROR_setvalue-nre`): this shift is deterministic
and reproduces in fresh processes on every run.

## Hypotheses investigated and eliminated

Do not re-investigate these; each was tested directly:

- **Data/value mismatch** (`HJ` = `2` does not equal the option label `2.`) — exact option
  values produce the same shifted baseline.
- **Widget too small for the text** — the text width is ~7 pt in a 14.24 pt box; a taller
  box renders the same font correctly.
- **`/Ff` flag difference between templates** — no `/Ch` field in either template carries
  the `Combo` bit, yet placement tracks the widget height; the flags are not the
  discriminator.
- **Wrong font in the generated appearance** — `/F1` is the template's BerlinType-Regular
  at the `/DA` size.
- **`FlattenFields` displacement** — the shift exists before flattening; flattening copies
  the appearance verbatim (`/Fm6`).
- **Relation to `ERROR_setvalue-nre`** — deterministic across fresh processes, no JIT or
  process-state involvement.
- **Quirk of the manual reference file** — the template's own shipped appearance contains
  no text at all, and the editor-generated reference is consistent with normal combobox
  rendering; the deviation is on the iText side.

## Practical consequences

- Every `/Ch` field of `test_Notenzeugnis.pdf` (`Halbjahr`, `Bezirk`, `Entscheidung`,
  `Fremdsprache`) is affected in **every** tool-filled output; `/Tx` and `/Btn` fields are
  fine.
- The value is not lost: it is drawn, shifted ~4 pt down, with the bottom ~0.8 pt of the
  glyphs clipped; visually the value hugs/crosses the lower field edge.
- Other templates are affected only where a combobox/listbox widget is shorter than the
  line box iText centers (≈ 15.8 pt for BerlinType 10.5; the `test.pdf` combobox at
  19.3 pt is safe) — that is the „manchmal" of the backlog entry.

## Fix candidates (undecided)

1. **FillPDF-side:** after `SetValue`, patch the `/AP /N` stream of `/Ch` fields ourselves
   (draw the value with a corrected baseline via `PdfCanvas`), keeping iText for everything
   else. Local, deterministic; needs a failing-first Pester test
   (assert on the `Td` operator of the generated appearance).
2. **Template-side:** raise the affected widget heights to ≥ 16 pt. No code change, but
   changes the form layout and only fixes this template.
3. **Upstream iText:** report the choice-field placement for short widgets. Release-
   dependent.
4. Combination: (1) now, (3) in parallel.

## Side observations (other BACKLOG entries)

- Date columns from the XLSX currently arrive in field values as raw .NET `DateTime`
  strings (`11/27/2026 00:00:00`, `01/01/2000 00:00:00`) — direct confirmation of the P0
  entry in „Daten & Eingabe" (dd.MM.yyyy formatting).
- The tool writes the raw table value (`2`) into `/Ch` fields instead of the matching
  option label (`2.`); iText renders the raw value. Input for the P1 entry
  „Übersetzungsschicht" in „Daten & Eingabe".

## Environment and versions

- pwsh 7.7.0, iText 9.8.1.1 (vendored in `lib/`, netstandard2.0 assets), ImportExcel
  7.8.10 — identical to `ERROR_setvalue-nre` (environment details there).
- Analysis performed with the vendored iText through `functions/Import-iText.ps1`;
  structural dumps of the three PDFs plus regenerated fills (un-flattened and flattened)
  into `$env:TEMP`, never into `out/`.

## Appendix: investigation artifacts

`fillpdf-probe/probe.ps1` — consolidated, self-contained probe script. It

1. dumps the `Halbjahr` field structure (incl. `/Ff` bit decode and `/Opt` entries) and the
   decoded `/AP /N` stream of the template, `out\test_Notenzeugnis_filled_25.pdf` and
   `out\test_Notenzeugnis_manuellAusgefüllt.pdf` (each skipped with a note if absent), plus
   a `/Ch` overview (rect + `/Ff`) of both templates,
2. regenerates the row-25 fill un-flattened (same code path as `FillPdf.ps1`) and dumps
   the iText-generated appearance, and
3. runs the value/field matrix (`Halbjahr` = `1.`, `2.`, `1`, `2`, `X`, `  ` plus `Bezirk`,
   `Entscheidung`, `Fremdsprache`, `Klasse`, `Datum`).

All generated PDFs and the report (`choice-appearance-shift-report.txt`) go to
`$env:TEMP\fillpdf-choice-appearance-shift\`; the script only reads repository files.

## Resolution (2026-11-27)

Fix candidate 1 (FillPDF-side appearance repair) was implemented and is recorded as
ADR 0005 (`docs/adr/0005-repair-choice-field-appearance-baselines.md`):
`functions/Update-ChoiceFieldAppearances.ps1`, called by `Set-PdfFormFields` after the
value loop and before `FlattenFields`, rewrites the `y` operand of the first `Td` in every
`/Ch` widget's `/AP /N` stream when the baseline is negative, centering the font's line box
(ascent/descent from the appearance font's `/FontDescriptor`, size from `Tf`, height from
the widget `/Rect`). Plan, probes and test evidence:
`docs/plans/choice-field-appearance-repair/plan.md` — RED first (failing test at exactly
−0.80591), then GREEN: focused test file 15/15, full suite 35/35, smoke harness
`test/test_FillPDF.ps1` green; probe rerun shows all four `/Ch` fields at ≈ +3.51 pt,
`test.pdf` combobox still +6.04, `/Tx` fields unchanged (22.08/4.21, 33.14/2.79).

Verified effect: `Halbjahr` = `2.` now draws at `1.5 3.50599 Td` (was `1.5 -0.80591 Td`).
The `test_CombinationFields.pdf` height sweep (nine `/Ch` widgets, 4.548–15.898 pt at 8 pt;
fixture evaluation in the plan) confirms the rule across heights: the six widgets below
the 8 pt line box are repaired to the centered baseline, the three taller ones stay
byte-identical. The editor-exact variant (ascent/descent from the embedded font program's
`hhea`/OS-2 win metrics, → +3.1805 pt) is deferred as BACKLOG P3. The upstream report
(candidate 3) remains a separate, optional decision. Shipped in the atomic commit
„Repair choice-field appearance baselines after SetValue with tests and docs“
(2026-11-27, master — see `git log`).
