# ADR 0005: Repair choice-field appearance baselines after `SetValue`

## Status

Accepted — 2026-11-27

## Context

- The backlog entry „Format ausgefüllter PDF-Felder" (P0, `docs/BACKLOG.md`) reported
  that the value of a choice field is visibly shifted downward in tool-filled output.
- The investigation
  (`docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`)
  verified the root cause: iText 9.8.1.1 regenerates the `/AP /N` appearance stream of
  `/Ch` fields on `SetValue()` and places the first `Td` baseline at `height/2 − K` with a
  font-metrics-dependent `K` (7.892 pt for BerlinType-Regular 10.5 pt; in the
  `test_CombinationFields.pdf` sweep at 8 pt the empirical rule is `y = h − 12.59 pt`).
  Every `/Ch` widget shorter than the centered line box (~15.8 pt at 10.5 pt) therefore
  gets a **negative** baseline — text drawn below the widget bottom and clipped. All four
  `/Ch` fields of `test_Notenzeugnis.pdf` (≈14.17 pt tall) are affected in every filled
  output; the 19.3 pt combobox of `test.pdf` (+6.04) is fine. `FlattenFields` copies the
  broken appearance verbatim. A manually filled reference
  (`out/test_Notenzeugnis_manuellAusgefüllt.pdf`) draws `2 3.1805 Td`.
- The plan with tasks, probes and test evidence is
  `docs/plans/choice-field-appearance-repair/plan.md`.

## Decision

- New function `functions/Update-ChoiceFieldAppearances.ps1`, called by
  `Set-PdfFormFields.ps1` after the value loop and before `FlattenFields`, so flattened
  and un-flattened outputs both benefit and every caller is covered.
- **Minimal operand patch**: only the `y` operand of the first `Td` in every `/AP /N`
  stream of every `/Ch` widget is rewritten; the rest of the stream stays byte-identical.
  Write-back via `PdfStream.SetData` with the raw (decoded) bytes — `SetData` clears
  `/Filter` itself and the writer recompresses on close (verified by the Task 1 probe;
  iText API docs cited in the plan).
- **Trigger**: first `Td` baseline `y < 0` **and** corrected `y` > current `y`. Only proven
  broken placements are patched; healthy fields, `/Tx`/`/Btn` fields and already-repaired
  output are skipped, so an upstream iText fix silently turns the repair into a no-op.
  The `corrected > y` half keeps the function idempotent even for widgets shorter than the
  line box, whose *centered* baseline is itself negative.
- **Corrected baseline from font metrics, not a magic constant**:
  `y = (h − (ascent + |descent|)·size/1000)/2 + |descent|·size/1000`, with `h` from the
  widget `/Rect`, `size` from the `Tf` operand, and `ascent`/`descent` from the appearance
  font's `/FontDescriptor` (resolved via the stream's `/Resources /Font`, falling back to
  the field's and the AcroForm's `/DR`). Metric source decision (2026-11-27): use the
  `/FontDescriptor` now (BerlinType-Regular 969/−287 → +3.506 pt for `Halbjahr`); sourcing
  ascent/descent from the embedded font program's `hhea`/OS-2 win metrics (1067/−323 →
  +3.1805 pt, bit-identical to the editor reference) is deferred as BACKLOG P3.
  If metrics cannot be resolved, the widget is skipped — never guessed.
- PDF dictionary access uses the KeySet-walk pattern (static `[PdfName]::` access fails
  with a CLS error, see the analysis probe).

## Consequences

- Positive: all four Notenzeugnis `/Ch` fields now draw at ≈ +3.51 pt (≥ 0, inside the
  widget; editor reference +3.18). The `test_CombinationFields.pdf` height sweep (nine
  widgets, 4.548–15.898 pt at 8 pt): the six broken ones are repaired to the centered
  baseline (0.383 / 1.783 / −1.042 / −0.342 / 1.083 / 2.508 — the two negatives are
  widgets shorter than the 8 pt line box, raised from −8.04/−6.64 to the best possible
  centering), the three healthy ones stay byte-identical (0.45685 / 1.91 / 3.31).
- Positive: field values are unchanged; flattened outputs carry the corrected baseline
  (baked into the page form XObject); `test.pdf` combobox (+6.04) and `/Tx` fields
  (22.08/4.21, 33.14/2.79) are untouched — guarded by tests.
- Positive: idempotent — a second pass returns 0 (tested on Notenzeugnis and the sweep).
- Positive: self-disabling — if iText ever fixes the placement, `y ≥ 0` makes the repair
  a no-op; the Pester tests assert concrete `Td` operands, so an iText upgrade that changes
  the output format trips them loudly.
- Scope limits (documented): multi-line wrapped values shift as a block via the first
  `Td` (subsequent `Td`s are relative); a full multi-line cure is out of scope because the
  known data never wraps and editors draw a single line too. The `x` operand (iText 1.5 vs
  editor 2.0) and the clip inset are deliberately left untouched — visually irrelevant and
  keeps the diff to one number.
- Security: appearance streams of untrusted PDFs are parsed with fixed regexes only; no
  `Invoke-Expression`, no path handling; unrecognized structures are skipped; field values
  are never logged (only the repair count, via `Write-Verbose`).
- Tests: `test/Set-PdfFormFields.Tests.ps1` (RED first at −0.80591, then GREEN — 15/15 in
  the file, full suite 35/35, smoke harness `test/test_FillPDF.ps1` green).

## Alternatives considered

- **Template-side**: raise the affected widget heights to ≥ 16 pt — rejected: changes the
  form layout, fixes only this one template, and leaves the underlying defect in place
  for other templates.
- **Upstream iText report only** (analysis fix candidate 3) — deferred: release-dependent
  and outside this project's control; the local fix ships now, the upstream report stays a
  separate optional decision in the plan.
- **Full appearance regeneration** (rebuild the whole `BT … ET` block, re-wire
  `/Resources`) — rejected as the primary approach: more invasive, needs font re-wiring
  and PDF-string escaping; kept as the fallback if the operand patch proves brittle across
  iText versions (plan Task 1).
- **Editor-exact baseline via embedded-font `hhea`/OS-2 win metrics** — deferred (BACKLOG
  P3): +3.1805 vs +3.506 pt is a 0.33 pt difference (2.3 % of the 14.17 pt box), visually
  indistinguishable, while the descriptor works without an embedded font file and without
  binary sfnt parsing; implement only if the descriptor-based result is not to our liking.
- **Magic constant / fixed offset** (e.g. always add ~4 pt or hardcode +3.18) — rejected:
  the defect is height- and font-dependent (the „manchmal" of the backlog entry —
  `y = h − 12.59 pt` at 8 pt in the sweep fixture vs `height/2 − 7.892 pt` at 10.5 pt in
  Notenzeugnis), so a constant calibrated to one template would not generalize.
