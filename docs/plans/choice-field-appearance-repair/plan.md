# TODO: Add git-worktree workflow, to enable implementation of this feature in parallel to other features

# Implementation Plan: Repair choice-field appearance baselines (BACKLOG „Format ausgefüllter PDF-Felder", P0)

## Status

Planned — no task started.

This file is plan and task tracker in one: the checkboxes below are the only
progress record; there is no separate todo file. Update this section and the
checkboxes as work proceeds, and record probe/test evidence inline under the
task that produced it. To resume after a session break: read this section, find
the first unchecked task, load the skill it names.

Session slicing for executing agents:

- Phases 1–2 in one session — the RED state (the failing repair test) must
  never persist across a session boundary or a commit.
- Phases 3–4 in a second session.
- Phase 5 only after the human gate (see Decisions and Human Gates).

## Overview

After `SetValue`, iText 9.8.1.1 places `/Ch` choice-field text at
`baseline = height/2 − K`; in the four ~14.17 pt-tall choice fields of
`test_Notenzeugnis.pdf` this lands at −0.81 pt, below the widget bottom, so
every filled (and flattened) output draws the value shifted ~4 pt down and
clipped (analysis:
`docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`,
fix candidate 1). The fix adds a FillPDF-side repair: after `SetValue`, rewrite
the y operand of the first `Td` in every `/Ch` appearance whose baseline is
negative, so the text is vertically centered like PDF editors render it.
Guarded so healthy appearances and all other field types stay byte-identical,
and self-disabling if iText ever fixes its generator.

## Architecture Decisions

1. **Minimal operand patch instead of regenerating the appearance.** The defect
   is one number (`1.5 -0.80591 Td`); background, clip, font resource and text
   operands are all correct. Rewriting only the first `Td` y keeps the diff
   minimal, needs no PDF-string escaping and no font re-wiring. Fallback if
   stream parsing proves brittle across iText versions: regenerate the whole
   `BT … ET` block, reusing the stream's `/Resources`.
2. **Trigger: first text baseline `y < 0`.** Only broken placements are patched.
   Healthy fields (`test.pdf` combobox at +6.04), already-repaired output and
   non-`/Ch` fields are skipped; an upstream iText fix silently turns the
   repair into a no-op. Deliberately narrower than "not centered" — we only
   correct what we have proven broken. Refinement (2026-11-27, CombinationFields
   sweep, see „Fixture evaluation" below): a widget shorter than the line box
   (e.g. 4.55 pt at 8 pt font) has a negative *centered* baseline, so the guard
   is `y < 0` **and** corrected `y` > current `y` — a second pass then patches
   nothing (idempotent) even for those widgets.
3. **Corrected baseline from font metrics, not a magic constant.**
   `y = (h − (ascent + |descent|)·size/1000)/2 + |descent|·size/1000`, with
   ascent/descent from the appearance font's `/FontDescriptor`, size from the
   `Tf` operand, height from the widget `/Rect`. Yields ≈ +3.5 pt for
   BerlinType 10.5 in 14.17 pt (editor reference: +3.18). Tests assert a range
   (≥ 0, within 2.5–4.5 for this template), not an exact value.
   Decision confirmed 2026-11-27 (user): implement with `/FontDescriptor`
   metrics — BerlinType-Regular descriptor 969/−287 gives +3.506 pt. The
   editor-exact variant, sourcing ascent/descent from the embedded font
   program's `hhea` / OS-2 win metrics (BerlinType 1067/−323 → +3.1805 pt,
   bit-identical to the `out/test_Notenzeugnis_manuellAusgefüllt.pdf`
   reference `2 3.1805 Td`), is documented as a deferred enhancement
   (BACKLOG P3) and implemented later only if the descriptor-based result
   is not to our liking.
4. **New function `Update-ChoiceFieldAppearances`, wired into
   `Set-PdfFormFields`.** One function per file, approved verb,
   `[CmdletBinding()]`, German comment-based help — like the existing
   `functions/*.ps1`. It takes the open `PdfAcroForm`, patches in memory and
   returns the number of repaired appearances. `Set-PdfFormFields.ps1` calls it
   after the value loop, before `FlattenFields`, so un-flattened and flattened
   outputs both benefit and every caller (FillPdf.ps1, tests, smoke harness)
   is covered.
5. **Scope limits, documented:** multi-line (wrapped) values are shifted as a
   block by the first-`Td` correction (subsequent `Td`s are relative); a full
   multi-line cure is out of scope because the known data never wraps and
   editors draw a single line too. If font metrics cannot be resolved from the
   appearance resources, the widget is skipped (never guessed).

## Fixture evaluation: `test_CombinationFields.*` (2026-11-27)

The untracked fixtures `test/pdf-templates/test_CombinationFields.pdf`,
`test/test-data/test_CombinationFields.csv`,
`test/test-mapping/mapping_CombinationFields.json` plus the user-generated
evidence `out/test_CombinationFields_filled_1.pdf` (gitignored) were evaluated
for documenting and testing the centering rules:

- The template is a **height sweep**: nine `/Ch` comboboxes (`Ff` = 393216, no
  Combo bit), all 18.752 pt wide, heights 4.548 / 5.948 / 7.398 / 8.798 /
  10.198 / 11.648 / 13.048 / 14.498 / 15.898 pt, `/DA` = `/F2 8 Tf`
  (Segoe UI, descriptor Ascent 1079 / Descent −250 → line box
  L = 10.632 pt at 8 pt).
- The CSV has one synthetic row (columns `30mm`…`70mm` = `2.;1.;2.;…`), the
  mapping wires the nine fields to the nine columns.
- In the filled evidence output the first `Td` y follows **y = h − 12.59 pt
  exactly** across all nine widgets (slope 1.0): six negative baselines
  (−8.04 … −0.94) and three positive (0.45685, 1.91, 3.31). The sweep brackets
  the trigger threshold: at 8 pt font every widget below ~12.59 pt is broken,
  taller ones are not — a direct picture of the „manchmal“.
- **Use:** tests fill CSV row 1 un-flattened and assert the centering rule over
  the whole sweep — the six broken fields get the centered baseline
  `(h − 10.632)/2 + 2` (expected: 1.783, 0.383, −1.042, −0.342, 1.083, 2.508;
  the two negative ones are shorter than the line box, so centering keeps the
  baseline below 0 but far above iText's −8.04/−6.64), the three taller fields
  keep their iText baselines byte-identically. The `out/` file stays evidence
  only — tests regenerate everything from template + CSV + mapping and never
  read `out/`.

## Tasks

### Phase 1 — Groundwork and RED (reproduction test)

- [x] **Task 1: Verify iText stream-rewrite mechanics** (scratch probe, no
      repo changes) — skill: `source-driven-development`
  - Probe in `$env:TEMP`: open the template, fill one field un-flattened,
    rewrite the `/AP /N` stream via `PdfStream.SetData` (byte-identical first,
    then a changed operand), settle how `/Filter /FlateDecode` must be handled
    (drop it or recompress), save, read the output back with iText and confirm
    the field value and the modified operator. Check the official iText docs
    for `SetData` semantics and record the citation URL in the findings below.
  - Acceptance: a valid rewritten output PDF with only the intended bytes
    changed; `/Filter` handling settled.
  - Verification: probe run; findings recorded inline.
  - Dependencies: none. Files: none (scratch in `$env:TEMP`). Scope: S.
  - Findings (2026-11-27, probe in `$env:TEMP\fillpdf-task1-probe\`; docs:
    .NET API `https://api.itextpdf.com/iText/dotnet/latest/classi_text_1_1_kernel_1_1_pdf_1_1_pdf_stream.html`
    — `SetData(byte[])` „Sets `bytes` as stream's content“; Java API
    `https://api.itextpdf.com/iText/java/latest/com/itextpdf/kernel/pdf/PdfStream.html`
    — the bytes „are considered to be a raw data … Data compression … is
    handled on stream writing to the output document“):
    - `PdfStream.SetData(rawBytes)` replaces the content and **clears
      `/Filter`/`/DecodeParms` itself**; the writer recompresses on close and
      re-adds `/Filter /FlateDecode`. No manual `/Filter` handling needed.
    - Variant A (SetData with the byte-identical decoded content of the
      regenerated `/AP /N` after `SetValue`): output reopens, decodes to the
      identical text, field value intact → byte-identical round-trip proven.
    - Variant B (SetData with `1.5 -0.80591 Td` → `1.5 3.5 Td`): output decodes
      to the modified operator, value intact → the operand patch recipe works.
    - Variant E (stream still carrying `/Filter /FlateDecode` because `SetValue`
      was not called): SetData clears the filter in memory; output still valid
      and recompressed → the recipe is safe even for non-regenerated streams.

- [x] **Task 2: Add failing + guard Pester tests to
      `test/Set-PdfFormFields.Tests.ps1`** — skill: `test-driven-development`
  - New `Describe` block with an AP/N helper (KeySet-walk pattern, no static
    `[PdfName]::` access — cf. the analysis probe
    `docs/analyses/ERROR_choice-field-appearance-shift/fillpdf-probe/probe.ps1`)
    that extracts the first `Td` operands of a field's `/AP /N`. Fixtures:
    `test_Notenzeugnis.pdf` and `test.pdf`; temp outputs, never `out/`.
  - Tests (names per repo convention, plain-English behavior):
    1. "places the value of a short choice field inside the widget box" — fill
       `Halbjahr = '2.'` un-flattened; first `Td` y must be ≥ 0 (RED: currently
       −0.80591).
    2. "keeps the field value unchanged after repairing the appearance" —
       `GetValueAsString` still `'2.'`.
    3. "does not modify correctly placed choice fields" — `test.pdf`
       `Kombinationsfeld 1 = 'Eintrag2'`; first `Td` y stays 6.04 (green
       pre-fix; guard).
    4. "does not modify text field appearances" — Notenzeugnis `Klasse = '3a'`;
       first `Td` stays 22.08 / 4.21 (green pre-fix; guard).
    5. "centers every broken choice field of the CombinationFields height sweep" —
       fill `test_CombinationFields.pdf` with row 1 of `test_CombinationFields.csv`
       via `mapping_CombinationFields.json`, un-flattened; the six fields below
       the 12.59 pt line box must get the centered baseline (within 0.01 pt of
       `(h − 10.632)/2 + 2`), the three taller fields keep 0.45685 / 1.91 / 3.31
       (RED pre-fix for the six).
  - Acceptance: test 1 fails with the exact observed baseline (−0.80591);
    tests 2–4 pass against the unfixed code; test 5 fails on the six broken
    fields.
  - Verification: `Invoke-Pester -Path ./test/Set-PdfFormFields.Tests.ps1
    -Output Detailed` → RED for the right reason.
  - Dependencies: Task 1. Files: `test/Set-PdfFormFields.Tests.ps1`. Scope: S.

### Checkpoint: RED confirmed

- [x] Test 1 fails on the exact observed baseline (−0.80591); guards 2–4
      green; rest of the pre-existing suite green. (2026-11-27: `Invoke-Pester
      -Path ./test/Set-PdfFormFields.Tests.ps1` → 8 passed, 2 failed — test 1
      at −0.80591, sweep test failing on the six broken CombinationFields
      widgets, e.g. `Kombinationsfeld 1` at −2.39 instead of +1.783.)

### Phase 2 — GREEN (the repair)

- [x] **Task 3: Implement `functions/Update-ChoiceFieldAppearances.ps1` and
      wire it into `Set-PdfFormFields.ps1`** — skill: `test-driven-development`
      (GREEN step)
  - New function (CmdletBinding, German comment-based help, parameter `-Form`
    of type `[iText.Forms.PdfAcroForm]`): for every `/Ch` field → every widget
    → `/AP /N` stream: decode (ISO-8859-1), find the first `BT` block's `Tf`
    (size) and `Td` (x y). Skip when no text block, when `y ≥ 0`, or when
    ascent/descent cannot be resolved from the stream's `/Resources /Font`.
    Otherwise compute the centered baseline
    (`y = (h − (ascent + |descent|)·size/1000)/2 + |descent|·size/1000`, `h`
    from the widget `/Rect`), rewrite only the y operand, write the stream back
    (per Task 1 findings) and count the repair. Returns the count.
  - `Set-PdfFormFields.ps1`: call it after the value loop, before
    `FlattenFields`.
  - Test file: add the dot-source of
    `functions/Update-ChoiceFieldAppearances.ps1` to the `BeforeAll` — only now
    that the file exists (dot-sourcing a missing file fails the whole test
    file, so Task 2 must not add it).
  - Acceptance: Task 2 test 1 green; repairs counted (4 for a full
    Notenzeugnis row); guards 3–4 still green.
  - Verification: focused Pester file green; rerun
    `docs/analyses/ERROR_choice-field-appearance-shift/fillpdf-probe/probe.ps1`
    → all four `/Ch` fields ≥ 0, `test.pdf` combobox still +6.04, `Klasse`
    still 22.08/4.21.
  - Evidence (2026-11-27): `Invoke-Pester -Path ./test/Set-PdfFormFields.Tests.ps1`
    → 15/15 green. Probe rerun → Halbjahr/Bezirk/Entscheidung/Fremdsprache at
    +3.50599/+3.50599/+3.5065/+3.506 (all ≥ 0, within 2.5–4.5), `Klasse` still
    22.08/4.21, `Datum` still 33.14/2.79; guard test keeps the `test.pdf`
    combobox at +6.04. End-to-end `FillPdf.ps1` on the CombinationFields sweep
    (temp output dir) → the six broken widgets at 0.383/1.783/−1.042/−0.342/
    1.083/2.508 (centered; the two negatives are sub-line-box widgets, up from
    −8.04/−6.64), the three healthy ones byte-identical at 0.45685/3.31/1.91.
  - Dependencies: Task 2. Files: `functions/Update-ChoiceFieldAppearances.ps1`,
    `functions/Set-PdfFormFields.ps1`, `test/Set-PdfFormFields.Tests.ps1`
    (`BeforeAll` only). Scope: M.

### Checkpoint: GREEN confirmed

- [x] `Invoke-Pester -Path ./test` (full suite) green — 35 passed, 0 failed
      (2026-11-27); `pwsh -File test/test_FillPDF.ps1` (smoke harness) green —
      „All checks passed.“
- [x] Probe evidence reviewed: all four Notenzeugnis `/Ch` baselines ≥ 0
      (+3.50599/+3.50599/+3.5065/+3.506); `test.pdf` combobox unchanged (+6.04,
      guard test); `/Tx` unchanged (22.08/4.21, 33.14/2.79).

### Phase 3 — Hardening tests

- [x] **Task 4: Edge and regression tests** (same test file) — skill:
      `test-driven-development`
  - 5. "bakes the corrected baseline into the flattened output" — fill
     `Halbjahr` with flattening; the page form XObject with BBox
     `0 0 14.24 14.17` has first `Td` y ≥ 0.
  - 6. "leaves empty-valued choice fields valid" — `Halbjahr = '  '` (no text
     ops): no throw; output fields still readable.
  - 7. "is idempotent — a second repair pass patches nothing" — fill
     un-flattened, call `Update-ChoiceFieldAppearances` on the result document
     again → returns 0. Direct call in its own `Describe`; the dot-source from
     Task 3 covers it. Also over the CombinationFields sweep (covers the two
     sub-line-box widgets whose centered baseline stays negative: the
     corrected-`y` > current-`y` guard must make the second pass a no-op there
     too).
  - 8. "repairs all four choice fields of the Notenzeugnis template" — loop
     over Halbjahr, Bezirk, Entscheidung, Fremdsprache → each first `Td`
     y ≥ 0.
  - Acceptance: all green; no skipped tests.
  - Verification: `Invoke-Pester -Path ./test -Output Detailed`.
  - Evidence (2026-11-27): tests 5–8 added and green — flattened output carries
    the corrected baseline (page XObject BBox `0 0 14.2…` → Td y ≥ 0), empty
    value `  ` does not throw and stays readable, direct call repairs the four
    Notenzeugnis `/Ch` widgets in one pass (returns 4) and a second pass returns
    0, and the same idempotency holds over the CombinationFields sweep
    (returns 0 on the second pass, including the two sub-line-box widgets).
  - Dependencies: Task 3. Files: `test/Set-PdfFormFields.Tests.ps1`. Scope: S.

### Phase 4 — Documentation (Definition of Done)

- [x] **Task 5: ADR `docs/adr/0005-repair-choice-field-appearance-baselines.md`**
      — skill: `documentation-and-adrs`
  - Context (analysis summary + link), decision (operand patch, `y < 0`
    trigger, metric-based baseline), alternatives considered (template height
    increase, upstream only, full appearance regeneration) and why
    rejected/deferred, consequences (self-disabling guard, iText-upgrade
    tripwire via tests).
  - Verification: ADR follows the numbering/style of 0001–0004.
  - Dependencies: Task 3 (decision must be proven). Files:
    `docs/adr/0005-repair-choice-field-appearance-baselines.md`. Scope: S.
  - Evidence (2026-11-27): ADR 0005 written in the 0004 style (Status/Context/
    Decision/Consequences/Alternatives), including the metric-source decision
    (FontDescriptor now, hhea/win metrics deferred as BACKLOG P3) and the
    trigger refinement.

- [x] **Task 6: Analysis doc „Resolution", BACKLOG, AGENTS.md** — skill:
      `documentation-and-adrs`
  - Analysis doc: add a „Resolution" section (ship date) naming the implemented
    fix, the commit and ADR 0005 (pattern: `ERROR_setvalue-nre`).
  - BACKLOG: per the human gate in Decisions and Human Gates — with approval,
    remove the P0 entry „Format ausgefüllter PDF-Felder" and fix the P0 count
    2 → 1; without approval, keep the entry and annotate it with the
    implemented fix and ADR 0005.
  - AGENTS.md: add `Update-ChoiceFieldAppearances.ps1` to the functions layout
    listing; add a conventions bullet (choice-field appearance baselines are
    repaired after `SetValue`, guarded by `y < 0` — see ADR 0005); add
    `docs/plans/<slug>/plan.md` to the layout with the single-file-tracker
    convention.
  - Verification: docs consistent with the code; DoD checklist
    (`.vibe/references/definition-of-done.md`) walked.
  - Dependencies: Tasks 3–5. Files: analysis doc, `docs/BACKLOG.md`,
    `AGENTS.md`. Scope: S.
  - Evidence (2026-11-27): analysis doc got a „Resolution (2026-11-27)" section
    (pattern of `ERROR_setvalue-nre`; commit hash is added in Phase 5 after the
    gated commit). BACKLOG P0 entry annotated with the implemented fix + ADR 0005
    and kept (P0 count stays 2 — removal needs explicit approval at the Phase 5
    gate); hhea variant is the new P3 entry. AGENTS.md: `Update-ChoiceFieldAppearances.ps1`,
    the three `test_CombinationFields.*` fixtures and `docs/plans/<slug>/plan.md`
    added to the layout, plus a conventions bullet for the guarded baseline repair.

### Checkpoint: Documentation complete

- [x] DoD walked: runs under pwsh 7 and verified at runtime (full suite 35/35,
      smoke harness green, probe rerun, e2e sweep run — code unchanged since),
      covered by tests (failing-first RED recorded), scoped to the task,
      documented (comment-based help with PDF/font glossary, ADR 0005, analysis
      Resolution, BACKLOG, AGENTS.md), security-reviewed (untrusted input:
      appearance streams parsed with fixed regexes only, unknown structures
      skipped, no value logging).

### Phase 5 — Ship (human gate)

- [x] **Task 7: Present evidence, commit after approval** — skill:
      `git-workflow-and-versioning`
  - Human gate first: present the GREEN evidence (test results, probe output)
    and the full diff to the user; commit only after approval.
  - One atomic commit (code + tests + docs + this plan file) in the style of
    „Isolate FillPdf runs in a child process with Pester tests" (c3e14c7),
    with the Vibe trailer; the commit message documents the guard behavior and
    the evidence.
  - Exclude the user's pending `FillPdf.ps1` comment edit (keep it unstaged).
  - Verification: `git status` clean except the known user edit.
  - Dependencies: Tasks 1–6 and the approval. Files: all of the above. Scope: S.
  - Evidence (2026-11-27): approved by the user at the Phase 5 gate (commit +
    BACKLOG P0 removal). Atomic commit „Repair choice-field appearance baselines
    after SetValue with tests and docs“ (2026-11-27, master — see `git log`) —
    11 files: the new function,
    the `Set-PdfFormFields` wiring, the tests, ADR 0005, this plan, the three
    `test_CombinationFields.*` fixtures, BACKLOG (P0 entry removed, count 2 → 1),
    the analysis Resolution, AGENTS.md. Final verification on the committed tree:
    full suite 35/35, smoke harness „All checks passed“. `git status` afterwards
    shows only the user's own unstaged edits (`FillPdf.ps1` comment edit,
    line-ending-only diff in `functions/Import-iText.ps1`, re-saved
    `test_Notenzeugnis.pdf`/`.xlsx` from the user's manual test).

## Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| `PdfStream.SetData` / `/Filter` semantics: writing uncompressed bytes to a stream whose dict says `/FlateDecode` corrupts it | Corrupt appearance streams, broken output PDFs | Task 1 probe proves a byte-identical round-trip and a modified round-trip before any production code; fallback: rebuild the `BT…ET` block instead |
| iText output format drift on a future upgrade | Patch silently stops matching | Pester tests assert the concrete operators → upgrade trips tests loudly |
| Font metrics unresolvable (no `/FontDescriptor`) | Miscomputed baseline | Skip the widget; never guess. Test covers the real template |
| Over-patching healthy appearances | Visual regressions elsewhere | Guard `y < 0` plus dedicated no-touch tests (`test.pdf` combobox, `/Tx` field) |
| Multi-line wrapped values | Second line may still sit outside | Documented scope; whole block shifts with the first `Td`; known data never wraps |
| PowerShell/iText port pitfalls (static `PdfName` CLS failure, `KeySet()` vs `GetKeys()`, pipeline unrolling of `PdfArray`, `GetRectangle()` → `ToRectangle()`) | Broken test helper code | Use the KeySet-walk pattern from the analysis probe script (`docs/analyses/ERROR_choice-field-appearance-shift/fillpdf-probe/probe.ps1`) |
| Security: appearance streams of untrusted PDFs | Malicious content | The repair only parses operators it understands and skips anything else; no `Invoke-Expression`, no path handling; values are never logged |

## Decisions and Human Gates

Questions from earlier drafts are resolved here; nothing is left to decide
mid-execution.

Decisions (made during planning — do not re-open while implementing):

- Baseline target: metric-centered (≈ +3.5 pt) with a range assertion (≥ 0,
  within 2.5–4.5 for this template), not the editor's exact +3.18. Flagged for
  review at the Phase 5 gate; no human input needed to proceed.
- ADR 3 metric source (2026-11-27, user decision): implement the corrected
  baseline from the appearance font's `/FontDescriptor` (+3.506 pt for the
  Notenzeugnis `Halbjahr` field). Reading ascent/descent from the embedded font
  program's `hhea`/OS-2 win metrics instead (+3.1805 pt — exactly what PDF
  editors write, see the fixture evaluation and BACKLOG P3) stays a deferred
  option, implemented later only if the descriptor-based centering is not to
  our liking.
- Commit granularity: one atomic commit (code + tests + docs + this plan),
  following the repo precedent „Isolate FillPdf runs in a child process with
  Pester tests" (c3e14c7); no code/docs split.
- Upstream iText report (analysis fix candidate 3): explicitly out of scope; a
  separate, optional decision once this plan ships.

Human gates (blocking; approval is never assumed):

- BACKLOG P0 removal (in Task 6): remove „Format ausgefüllter PDF-Felder" and
  fix the P0 count 2 → 1 only with approval; without approval, keep the entry
  and annotate it with the fix and ADR 0005.
- Ship (Task 7): present evidence and diff; commit only after approval
  (Definition of Done: human approval before merge/commit).
