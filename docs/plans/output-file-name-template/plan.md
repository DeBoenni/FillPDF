# Implementation Plan: Custom output file names via the mapping (`_fileName` + `counter`)

## Status

**Planning — 2026-12-08 (spec approved by the user with answers recorded in the
spec).** Execution branch to be cut: `feature/output-file-name-template` off
`master` @ `62670c1`. The approved spec lives at
`docs/specs/output-file-name-template.md` (answers at the bottom: reserved key
`_fileName` confirmed; within-run collision = hard error; `counter` allowed in
field entries too; invalid characters replaced with `_`; name > 200 chars =
hard error).

This file is plan and task tracker in one: the checkboxes below are the only
progress record; there is no separate todo file. Update the checkboxes as work
proceeds and record probe/test evidence inline under the task that produced it.
To resume after a session break: read this file, find the first unchecked task,
load the skill it names.

Session slicing for executing agents:

- Phase 0 (branch + spec/plan commit) and Phase 1 (RED tests) in one session —
  the RED state must never persist across a commit.
- Phases 2–3 in a second session.
- Phase 4 only after the human gate (see Decisions and Human Gates).

## Overview

Today `FillPdf.ps1` hardcodes the output name per row:
`'{0}_filled_{1}.pdf' -f $templateFileName, $rowIndex`. The feature adds a
reserved top-level mapping key `_fileName` whose value is a normal ADR 0007
entry (one source key + modifiers), plus a new per-row source key `counter`.
The resolved name is sanitized, extension-normalized, length-capped and
containment-checked before it is joined under `-OutputDir`; a within-run
collision is a hard error. Without `_fileName`, naming stays byte-identical to
today. Full contract: `docs/specs/output-file-name-template.md`.

## Architecture Decisions

1. **Reserved key extraction in `Resolve-Mapping`.** `_fileName` is removed from
   the parsed mapping entries *before* field validation, validated through the
   exact same per-entry code path as a field entry (key `_fileName`), then moved
   out of the result into an optional `[ref]` out parameter
   (`-FileNameSpec ([ref]$fileNameSpec)`). The return type stays the ordered
   field→spec hashtable — existing callers and tests are unaffected. All three
   `-Mapping` input forms (path | JSON string | object) work unchanged.
2. **`counter` is a first-class source key** in `$sourceKeys` (and in
   `concatElementSourceKeys`), so it is valid in every mapping entry, field or
   `_fileName`. Value: an integer (`"counter": 5` → start at 5) or an object
   `{ "start": <int>, "pad": <int> }` (defaults `start = 1`, `pad = 0`);
   resolved value = `start + rowIndex - 1`, zero-padded to `pad` digits when
   `pad > 0`. `ConvertTo-FieldMap` gains an optional `[int]$RowIndex = $null`;
   resolving `counter` without `-RowIndex` throws a clean error naming the
   field only. `FillPdf.ps1` always passes the 1-based row index.
3. **New function `functions/ConvertTo-SafeOutputPath.ps1`**
   (`ConvertTo-SafeOutputPath -OutputRoot <resolved> -Name <resolved name>`),
   one function per file per repo convention, dot-sourced automatically by
   `FillPdf.ps1`'s `functions/*.ps1` glob. It does, in order: sanitize the name
   to a single segment (path separators, `..` segments and the fixed Windows
   invalid-name set (control chars 0-31 plus `: \ / * ? " < > |`) → `_`; trim leading/trailing
   whitespace and dots; append `_` to Windows reserved device names `CON`,
   `PRN`, `AUX`, `NUL`, `COM1-9`, `LPT1-9`; empty remainder → throw), enforce
   the 200-char cap on the name part (throw), strip a trailing `.pdf`
   (case-insensitive) and append `.pdf`, join under `-OutputRoot`, make the
   result absolute and verify via `GetRelativePath` that it stays under the
   root (security-checklist containment pattern — defense in depth, e.g.
   against NTFS alternate data streams). Returns the full output path. All
   error messages name the construct or row only — never the resolved value.
4. **`FillPdf.ps1` wiring.** After `Resolve-Mapping`, the `_fileName` spec is
   checked for ambiguity: if present *and* the template has a field literally
   named `_fileName` → clean throw. Per row: if a spec exists, resolve it via
   `ConvertTo-FieldMap -Row $row -FieldToColumn @{ '_fileName' = $fileNameSpec }
   -Variables $variablesTable -RowIndex $rowIndex` (the single-entry map reuses
   the whole pipeline incl. `concat`/`separator`/`dateFormat`/`map`), take the
   one value, pass it through `ConvertTo-SafeOutputPath`; the per-row call is
   wrapped so name errors are prefixed `row <n>:` without echoing the value.
   Without a spec: `'{0}_filled_{1}.pdf'` exactly as today. A
   `[System.Collections.Generic.HashSet[string]]` with
   `OrdinalIgnoreCase` tracks the run's output paths; a duplicate →
   `throw "row <n>: output file name collision ..."` (exit 1, no overwrite).
   Earlier-run files keep the documented overwrite behavior. Field resolution
   also gets `-RowIndex $rowIndex` (so `counter` works in field entries).
   `Set-PdfFormFields` is not modified.
5. **Help text.** `FillPdf.ps1` `.OUTPUTS`/`.PARAMETER Mapping` document
   `_fileName` and `counter` (German, matching existing help); `Resolve-Mapping`
   and `ConvertTo-FieldMap` help gain the new parameter/key; the new function
   gets full comment-based help like `Import-iText.ps1`.
6. **Docs.** New `docs/adr/0009-output-file-name-template.md` (Status/Context/
   Decision/Consequences/Alternatives, 0001–0008 style). `AGENTS.md` layout gains
   `docs/specs/` and `functions/ConvertTo-SafeOutputPath.ps1`, and the extended
   -mapping bullet mentions `_fileName`/`counter`. Spec status flips from DRAFT
   to Accepted. The pre-existing uncommitted `docs/BACKLOG.md` modification is
   unrelated to this feature and stays untouched.

## Tasks

### Phase 0 — Branch, spec and plan commit (git practice)

- [x] **Task 0: Cut the feature branch and commit the approved spec + plan** —
  skill: `git-workflow-and-versioning`
  - `git checkout -b feature/output-file-name-template` off `master` @
    `62670c1`; commit only `docs/specs/output-file-name-template.md` and
    `docs/plans/output-file-name-template/plan.md` as
    `docs: spec and plan for custom output file names (_fileName + counter)`
    (Vibe trailer per repo convention). Do not touch the unrelated uncommitted
    `docs/BACKLOG.md` change. Never commit `out/`.
  - One commit per task afterwards, short imperative subject + Vibe trailer;
    tests green before every commit; branch deleted only after merge, as a
    separate explicit decision.
  - Acceptance: branch exists at `62670c1` + one docs commit; working tree
    otherwise unchanged.
  - Verification: `git status`, `git log --oneline -3`.
  - Dependencies: none. Files: `docs/specs/…`, `docs/plans/output-file-name-template/plan.md`.
    Scope: XS.

### Phase 1 — RED (failing-first tests)

- [x] **Task 1: RED tests for the mapping schema** — skill:
  `test-driven-development`
  - `test/Resolve-Mapping.Tests.ps1` (extend): `_fileName` is extracted into
    the `[ref]` out parameter and absent from the returned field map; its entry
    is validated like a field entry (string shorthand → column spec; unknown
    key / two source keys / `dateFormat`+`map` → throw naming `_fileName`);
    `counter` accepted as source key with int value and with
    `{ start, pad }` object; invalid counter value (string, negative pad,
    unknown key in the object) → throw; `counter` as concat element.
  - `test/ConvertTo-FieldMap.Tests.ps1` (extend): `-RowIndex` + `counter` in a
    field entry (default start 1, `start`, `pad` zero-padding, value =
    `start + RowIndex - 1`); `counter` without `-RowIndex` → clean error naming
    the field; existing tests untouched and green.
  - Acceptance: new tests fail for the right reasons (parameter not found /
    `_fileName` still in the map / counter not resolved); pre-existing suite
    green.
  - Verification: `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"` (fresh process per run — ADR 0004/0006 SetValue-NRE hazard in long-lived sessions) → RED only in the new `It`s; record counts inline.
  - RED evidence (2026-12-08, pwsh 7.7.0, Pester 5.7.1, fresh process, full suite):
    `Tests Passed: 103, Failed: 39, Skipped: 0` — all 39 failures are the new `It`s
    (15 in `Resolve-Mapping (_fileName…)` with ParameterBindingException `-FileNameSpec`,
    6 in `ConvertTo-FieldMap (counter…)` with ParameterBindingException `-RowIndex` /
    "exactly one source key", 8 in the new FillPdf e2e Describe); the 100 pre-existing
    tests stayed green (the 9th new e2e It, default naming, passes already).
  - Dependencies: Task 0. Files: `test/Resolve-Mapping.Tests.ps1`,
    `test/ConvertTo-FieldMap.Tests.ps1`. Scope: M.

- [x] **Task 2: RED tests for safe output paths** — skill:
  `test-driven-development`
  - New `test/ConvertTo-SafeOutputPath.Tests.ps1` (dot-source the not-yet-existing
    function in one top-level `BeforeAll` — fails with „command not found“):
    separators/`..`/invalid chars (`a/b\c..d:e`) → `_`; trim of whitespace and
    dots; device names (`CON`, `COM1`) get `_`; empty/`..`-only → throw;
    >200 chars → throw; trailing `.pdf`/`.PDF` stripped then `.pdf` appended
    (never doubled); result is a single segment directly under `-OutputRoot`;
    containment: a crafted name that would escape the root is refused; error
    messages contain no resolved value.
  - Acceptance: RED for the right reason; suite otherwise green.
  - Verification: pinned-Pester run as above; counts inline.
  - RED evidence (same run as Task 1): all 11 `ConvertTo-SafeOutputPath` Its fail with
    `CommandNotFoundException: The term 'ConvertTo-SafeOutputPath' is not recognized`
    (guarded dot-source in the top-level BeforeAll) — counted in the 39 above.
  - Dependencies: Task 0. Files: new `test/ConvertTo-SafeOutputPath.Tests.ps1`. Scope: S.

- [x] **Task 3: RED end-to-end tests in `test/FillPdf.Tests.ps1`** — skill:
  `test-driven-development`
  - Script run as a child process in a temp dir (existing harness pattern):
    mapping with `_fileName` (concat of column + value + `counter` with pad)
    via path, raw JSON string and object input → expected file names on disk
    (e.g. `Mustermann_Max-001.pdf`); default mapping without `_fileName` →
    `test_filled_1.pdf` unchanged; within-run collision (two rows, same name)
    → exit 1, stderr names the row, no value echoed; template with a field
    literally named `_fileName` + reserved key in mapping → exit 1 ambiguity
    error; cell value with `/\..:` → sanitized name on disk; >200-char name →
    exit 1; `counter` in a regular field entry → field reads back the row
    number.
  - Acceptance: RED (exit codes / missing files); pre-existing tests green.
  - Verification: pinned-Pester run as above + `pwsh -File test/test_FillPDF.ps1`.
  - RED evidence (same run as Task 1): 8 of the 9 new e2e Its fail (missing files /
    wrong exit codes because `_fileName` is not extracted and `counter` is unknown);
    the default-naming It passes already — counted in the 39 above.
  - Dependencies: Tasks 1–2 (tests may land together; implementation not yet).
    Files: `test/FillPdf.Tests.ps1`, new fixtures `test/test-mapping/mapping_filename.json`,
    `test/test-data/data_filename.csv` (new small synthetic CSV with Nachname/Vorname —
    decided at implementation: `data.csv` stays untouched so the smoke harness row count
    and existing assertions are unaffected), `test/pdf-templates/test_filename_field.pdf`
    (generated with the vendored iText via TextFormFieldBuilder; fields `_fileName`,
    `Textfeld 1`). Scope: M.

### Checkpoint: RED confirmed

- [x] New tests fail for the right reasons only; full pre-existing suite green;
  evidence counts recorded inline under Tasks 1–3 (103 passed / 39 failed / 0 skipped,
  all 39 in the new Its, pwsh 7.7.0 + Pester 5.7.1, fresh process).

### Phase 2 — GREEN (implementation)

- [x] **Task 4: `Resolve-Mapping` — `_fileName` extraction + `counter` source** —
  skill: `test-driven-development` (GREEN)
  - Add `'counter'` to `$sourceKeys`/`$concatElementSourceKeys`; validate its
    value (int, or object with subset of `start`/`pad`, both ints, `pad >= 0`);
    validate the `_fileName` entry through the same per-entry validation, move
    it out of the result into `[ref]$FileNameSpec`; help text updated.
  - Acceptance: Task 1 tests green.
  - Verification: pinned-Pester run; counts inline.
  - GREEN evidence (2026-12-08): `Resolve-Mapping.Tests.ps1` + `ConvertTo-FieldMap.Tests.ps1`
    61 passed / 0 failed. Note: a [ref] out parameter unwraps after the call — the caller's
    variable holds the assigned value directly (tests use `$fileNameSpec['value']`).
  - Dependencies: Task 1. Files: `functions/Resolve-Mapping.ps1`. Scope: S.

- [x] **Task 5: `ConvertTo-FieldMap` — `-RowIndex` + `counter` resolution** —
  skill: `test-driven-development` (GREEN)
  - Optional `[int]$RowIndex = $null`; `Resolve-SourceValue` gains `'counter'`
    (throws naming the field when `-RowIndex` is `$null`; computes
    `start + RowIndex - 1`, zero-pads to `pad`); help text updated.
  - Acceptance: Task 1 ConvertTo-FieldMap tests green; existing tests untouched.
  - Verification: pinned-Pester run (61/0 in the two mapping files, see Task 4).
    Implementation note: the parameter is `[object]$RowIndex = $null` (an `[int]` default
    `$null` would silently become 0 in PowerShell); `counter` without `-RowIndex` throws
    naming the field.
  - Dependencies: Task 4. Files: `functions/ConvertTo-FieldMap.ps1`. Scope: S.

- [x] **Task 6: New `functions/ConvertTo-SafeOutputPath.ps1`** — skill:
  `test-driven-development` (GREEN)
  - Implement sanitize → cap → extension normalize → join → containment as
    decided above; full German comment-based help; `[CmdletBinding()]`.
  - Acceptance: Task 2 tests green.
  - Verification: pinned-Pester run — `ConvertTo-SafeOutputPath.Tests.ps1` 12 passed /
    0 failed (2026-12-08, Pester 5.7.1, fresh process).
  - Dependencies: Task 2. Files: `functions/ConvertTo-SafeOutputPath.ps1` (new). Scope: S.

- [x] **Task 7: `FillPdf.ps1` wiring** — skill: `test-driven-development` (GREEN)
  - `[ref]` extraction, ambiguity check against `$pdfFields`, per-row name
    resolution (spec → `ConvertTo-FieldMap` single entry with `-RowIndex` →
    `ConvertTo-SafeOutputPath`; else the unchanged default format), per-row
    error prefix `row <n>:` without values, collision `HashSet[string]`
    (OrdinalIgnoreCase) → throw, `-RowIndex` passed to the field-map call;
    `.OUTPUTS`/`.PARAMETER Mapping` help updated.
  - Acceptance: Task 3 e2e tests green; `Set-PdfFormFields` untouched.
  - Verification: pinned-Pester run + `pwsh -File test/test_FillPDF.ps1` (smoke).
  - GREEN evidence (2026-12-08, pwsh 7.7.0, Pester 5.7.1, fresh process): full suite
    `Tests Passed: 142, Failed: 0, Skipped: 0`; smoke harness exit 0, "All checks passed."
  - Dependencies: Tasks 4–6. Files: `FillPdf.ps1`. Scope: S.

### Checkpoint: GREEN confirmed

- [x] Full Pester suite green in a fresh process; smoke harness exit 0; manual
  e2e run in a temp dir with a `_fileName` mapping lists the expected file
  names; evidence recorded inline under Tasks 4–7.
  - 2026-12-08: Pester 5.7.1 fresh process, full suite 142/0/0; smoke exit 0;
    manual run `pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf
    -Data test/test-data/data_filename.csv -Mapping test/test-mapping/mapping_filename.json
    -OutputDir <tmp>` writes Mustermann_Max-001.pdf, Musterfrau_Erika-002.pdf.

### Phase 3 — Hardening (smoke harness + edge cases)

- [x] **Task 8: Smoke harness + edge cases** — skill: `test-driven-development`
  - `test/test_FillPDF.ps1`: one run with `mapping_filename.json` asserting the
    produced custom file names (and that the default run still writes
    `test_filled_<n>.pdf`); edge `It`s: `separator: ''`, `map` inside
    `_fileName`, `dateFormat` on an XLSX date column in `_fileName`,
    `_fileName` as plain string shorthand (column only), object `-Mapping`
    with `_fileName`.
  - Acceptance: harness exit 0; no skipped tests.
  - Verification: `pwsh -File test/test_FillPDF.ps1` + pinned-Pester full run.
  - Evidence (2026-12-08): harness exit 0, "All checks passed." — new falls 2c–2f assert
    `Mustermann_Max-001.pdf`/`Musterfrau_Erika-002.pdf` (concat + counter pad, separator ''),
    `Donald Duck.pdf` (string shorthand), `aktiv.pdf` (map inside `_fileName`),
    `2026-11-27.pdf` (dateFormat on the XLSX AusgDatum column); default runs still write
    `test_filled_1.pdf`. Full Pester suite after Task 8: 142 passed / 0 failed / 0 skipped
    (Pester 5.7.1, fresh process). Deviation: the object `-Mapping` form cannot cross a
    child-process boundary, so it is covered by the in-process Pester e2e It
    'accepts _fileName via an object -Mapping' in `test/FillPdf.Tests.ps1`.
  - Dependencies: Task 7. Files: `test/test_FillPDF.ps1`,
    `test/test-mapping/mapping_filename.json` (+ data fixture if new). Scope: M.

### Phase 4 — Documentation (Definition of Done) — only after human gate

- [x] **Task 9: ADR 0009, AGENTS.md, spec status** — skill:
  `documentation-and-adrs`
  - `docs/adr/0009-output-file-name-template.md`: reserved key `_fileName`,
    `counter` source, safety rules (sanitize/cap/extension/containment),
    collision = hard error, ambiguity rule, default unchanged, rejected
    alternatives (`{placeholder}` strings, separate CLI parameter, auto-suffix,
    truncation, replace-vs-error settled as replace / error).
  - `AGENTS.md`: layout gains `docs/specs/` + `ConvertTo-SafeOutputPath.ps1`;
    extended-mapping bullet mentions `_fileName`/`counter`.
  - Spec `Status:` → Accepted — 2026-12-08 (answers locked).
  - Acceptance: DoD Documentation section checked.
  - Verification: read-back of the three files; pinned-Pester run still green.
  - Evidence (2026-12-08, after human GREEN gate): `docs/adr/0009-output-file-name-template.md`
    written (Status/Context/Decision/Consequences/Alternatives, 0001–0008 style, rejected
    alternatives: `{placeholder}` strings, separate CLI parameter, auto-suffix, truncation,
    replace-vs-error); AGENTS.md layout gains `docs/specs/` + `ConvertTo-SafeOutputPath.ps1`
    and the extended-mapping bullet mentions `_fileName`/`counter`; spec Status flipped to
    Accepted — 2026-12-08. Read-back done; Pester 5.7.1 fresh process still 142/0/0.
  - Dependencies: Tasks 4–8. Files: `docs/adr/0009-….md`, `AGENTS.md`,
    `docs/specs/output-file-name-template.md`. Scope: S.

### Phase 5 — Ship (human gate)

- [x] **Task 10: Present evidence and diff; merge only on approval** — skill:
  `git-workflow-and-versioning`
  - Evidence presented to the human after Task 9 (2026-12-08): full suite 142/0/0
    (Pester 5.7.1, fresh process), smoke harness exit 0, 6 commits / 16 files (+1514/-21)
    on `feature/output-file-name-template` off `62670c1`; merge awaits explicit human
    approval.
  - 2026-12-08: human reviewed the evidence and chose "Do not merge yet" — branch left
    as-is for further review; nothing merged, nothing deleted.
  - 2026-12-14: human approval recorded — the human manually re-checked the test suite,
    reviewed every commit on the branch, and lifted the 2026-12-08 hold. Merge to
    `master` proceeds via PR (a direct push to master is hook-denied); branch deletion
    remains a separate decision.
  - Present: full-suite + smoke evidence, diff stat, ADR 0009. Commit/PR and
    merge to `master` happen only after explicit human approval (Definition of
    Done: human approval before merge); branch deletion is a separate decision.
  - Acceptance: human approval recorded; nothing merged before it.
  - Verification: `git log`, `git status` clean of `out/`.
  - Dependencies: Tasks 0–9. Files: none. Scope: XS.

## Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| `Resolve-Mapping` signature change breaks existing callers/tests | Regression | Optional `[ref]` param only; return type unchanged; existing tests must stay green untouched |
| `counter` resolved without `-RowIndex` (external caller) | Silent wrong value | Throws a clean error naming the field; unit test |
| Sanitization bypass (NTFS ADS `:`, unicode lookalikes, `..` as full segment) | Write outside `-OutputDir` | Invalid chars incl. `:` replaced with `_` on Windows; `..` only dangerous as a full segment → containment check via `GetRelativePath` refuses anything escaping the root (defense in depth); unit + e2e tests |
| Collision check wrong on case-insensitive file systems | Overwrite on Windows | `HashSet[string]` with `OrdinalIgnoreCase`; e2e collision test exits 1 |
| Error messages leak the resolved name (PII) | PII in stderr/logs | `ConvertTo-SafeOutputPath` messages never include the value; `FillPdf.ps1` prefixes only `row <n>`; test-asserted |
| Default naming regresses | Existing users break | Default path byte-identical (`'{0}_filled_{1}.pdf'`); existing smoke assertions (`test_filled_1.pdf`) are the guard |
| Template has a field literally named `_fileName` | Ambiguous mapping | Clean ambiguity error when both occur; e2e test |
| iText `SetValue` NRE in long-lived pwsh sessions (ADR 0004/0006) | Flaky test runs | Every suite pass in a fresh pwsh process with Pester pinned to 5.7.1 |
| RED state persists across a commit/session | Broken history | Phase 0+1 in one session; tests green before every commit |
| Pre-existing uncommitted `docs/BACKLOG.md` change gets swept into this branch | Unrelated diff in the feature | Task 0 commits only `docs/specs/` + `docs/plans/output-file-name-template/`; BACKLOG left untouched |

## Decisions and Human Gates

Decisions (locked with the user in the spec, 2026-12-08 — do not re-open while
implementing):

- Reserved top-level mapping key is `_fileName`; its value is a normal ADR 0007
  entry (string shorthand or one source key + modifiers), extracted before
  field-name validation; works for path | JSON-string | object `-Mapping`.
- New source key `counter` (int start, or `{ "start", "pad" }`), valid in any
  mapping entry incl. concat elements; resolves to `start + rowIndex - 1`,
  zero-padded to `pad`; default start 1 matches today's row numbering.
- Resolved names are sanitized (invalid chars/separators/`..` → `_`, trim,
  device-name guard), capped at 200 chars (hard error), extension-normalized
  (`.pdf`), and containment-checked under `-OutputDir` before any write.
- Within-run name collision = hard error (exit 1), never an auto-suffix;
  earlier-run files still overwrite (documented).
- No `_fileName` key → `<TemplateName>_filled_<RowNumber>.pdf` byte-identical.
- Template field literally named `_fileName` + reserved key in mapping →
  ambiguity error.
- Composition stays declarative (`concat` + `separator`); no `{placeholder}`
  template strings; no separate CLI parameter in this feature; no
  subdirectories in output names; mapping/data never evaluated (`code` stays
  rejected).
- Feature branch off `master` (`feature/output-file-name-template` @ `62670c1`).

Human gates (blocking; approval is never assumed):

- Phase 4 (docs/ADR) starts only after GREEN checkpoint is confirmed by the human.
- Ship (Task 10): present evidence and diff; merge to `master` and branch
  deletion only after explicit approval (Definition of Done: human approval
  before merge/commit).
