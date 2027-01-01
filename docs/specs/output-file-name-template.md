# Spec: Custom output file names via the mapping

Status: Accepted — 2026-12-08 (answers locked at the bottom of this file; implemented on
`feature/output-file-name-template`, decision recorded in `docs/adr/0009-output-file-name-template.md`,
plan `docs/plans/output-file-name-template/plan.md`)

## Objective

Today the file name of every filled PDF is hardcoded in `FillPdf.ps1`:
`<TemplateName>_filled_<RowNumber>.pdf` in `-OutputDir`. The user wants to
predefine a file naming scheme **through the mapping**, composed of fixed
texts, table columns, per-run values and an ascending counter. When no file
name template is given, the current default naming must stay byte-identical.

User story: "For each row I want `Nachname_Vorname-001.pdf` instead of
`test_filled_1.pdf`, where the number counts up per row."

Success looks like: one mapping entry controls all output names of a run;
existing mappings without that entry produce exactly the old names.

## Design (proposed)

### Reserved mapping key `_fileName`

The mapping object gains one reserved top-level key, `_fileName`. Its value
is a **normal mapping entry** in the ADR 0007 schema — a plain string
(column shorthand) or an object with exactly one source key plus modifiers.
It is extracted from the mapping *before* the field-name validation in
`FillPdf.ps1`, so it is never checked against the PDF's AcroForm fields.

```json
{
    "_fileName": {
        "concat": [
            { "column": "Nachname" },
            { "value": "_" },
            { "column": "Vorname" },
            { "value": "-" },
            { "counter": { "start": 1, "pad": 3 } }
        ],
        "separator": ""
    },
    "Textfeld 1": "LangerText"
}
```

produces `Mustermann_Max-001.pdf`, `Mustermann_Erika-002.pdf`, …

All three `-Mapping` input forms (file path, raw JSON string, object) work,
because the reserved key rides on the existing `Resolve-JsonInput` detection.

### New source key `counter`

`counter` resolves to the current data-row number: starts at `start`
(default 1 — matching today's row numbering), increments once per processed
row. Value is either a number (`"counter": 5` → starts at 5) or an object
`{ "start": 1, "pad": 3 }` → zero-padded (`001`). It is a per-row source like
`column`, so it is valid in any mapping entry (uniform schema), documented
mainly for `_fileName`.

### Reused machinery (no new concepts)

The `_fileName` entry goes through the exact same per-entry pipeline as field
entries (ADR 0007): resolve parts → `null`→`''` → `dateFormat` on date-typed
values → join with `separator` (default one space) → strict `map` lookup.
So fixed texts (`value`), columns, `-Variables`, env vars, dates and strict
translations all work in file names without new syntax.

### Safety rules for the resolved name (untrusted data → file system)

The resolved name comes from CSV/XLSX cells, so before any write it is:

1. **Sanitized to a single path segment**: path separators, `..`, and the fixed
   Windows set of invalid file name characters (control characters 0-31 plus
   `: \ / * ? " < > |`) are replaced with `_` — platform-independent, so the
   result is equally safe on every OS;
   leading/trailing whitespace and dots are trimmed; Windows reserved device
   names (`CON`, `PRN`, `AUX`, `NUL`, `COM1-9`, `LPT1-9`) get a `_` appended.
   If nothing usable remains → clean error naming only the row number.
2. **Length-capped**: name part longer than 200 chars → clean error naming
   only the row number (truncation would risk collisions).
3. **Extension normalized**: a trailing `.pdf` (case-insensitive) is removed,
   then `.pdf` is always appended — never a double extension.
4. **Containment-checked** (security checklist): the candidate path is made
   absolute and verified via `GetRelativePath` to stay under the resolved
   `-OutputDir` root; anything escaping it is refused. Defense in depth on top
   of step 1 (e.g. NTFS alternate data streams).
5. **Collision within a run = hard error** (exit 1): two rows resolving to
   the same name must not silently overwrite each other; the user adds
   `counter` to make names unique. Files from *earlier* runs keep the current
   overwrite behavior.

Error messages name only the row number / the offending construct — never the
resolved value (values may be PII; security checklist item "no row data in
logs").

### Default (unchanged)

No `_fileName` key in the mapping → `<TemplateName>_filled_<RowNumber>.pdf`,
exactly as today (`'{0}_filled_{1}.pdf'`), including row numbering from 1.

### Ambiguity rule

If the template PDF has a field literally named `_fileName` **and** the
mapping uses the reserved key, the run fails with a clean error (the key is
ambiguous); without the reserved key, a field named `_fileName` maps normally.

## Commands (examples for the finished feature)

```powershell
# default naming, unchanged
pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data test/test-data/data.csv -Mapping test/test-mapping/mapping.json -OutputDir out

# custom names from the mapping file
pwsh -File FillPdf.ps1 -Template t.pdf -Data data.csv -Mapping mapping-with-_fileName.json -OutputDir out

# object/JSON mapping input, same reserved key
pwsh -File FillPdf.ps1 -Template t.pdf -Data $rows -Mapping @{ '_fileName' = @{ concat = @('Nachname', @{ counter = @{ pad = 3 } }); separator = '_' }; 'Textfeld 1' = 'LangerText' } -OutputDir out
```

## Project structure (files this feature will touch — for the later plan)

- `functions/Resolve-Mapping.ps1` — recognize + strip `_fileName`, validate its entry with the existing code path, expose it without changing the return type for existing callers (e.g. optional `[ref]` out parameter).
- `functions/ConvertTo-FieldMap.ps1` — resolve `counter` (gains the row index); possibly a small dedicated resolver for the single `_fileName` entry reusing the same pipeline.
- New `functions/` helper (name TBD in plan, e.g. `ConvertTo-SafeFileName.ps1`) — sanitize + extension normalize + length cap, per safety rules above.
- `FillPdf.ps1` — per row: resolve file name (or default), containment check, collision check, then `Set-PdfFormFields` as today; help text (`.OUTPUTS`, `-Mapping`) updated.
- `test/…*.Tests.ps1` — new Pester suite; `test/test_FillPDF.ps1` — smoke coverage for a custom-name run and for the unchanged default.
- `docs/adr/0009-….md` — ADR recording the reserved key + `counter` + safety rules (decision record, written at implementation time per repo convention).

## Code style

Match the repo: one function per file in `functions/` with full comment-based
help (`.SYNOPSIS`/`.DESCRIPTION`/`.PARAMETER`/`.OUTPUTS`), German help text as
in the existing functions, `[CmdletBinding()]` on advanced functions,
declarative validation that throws before any PDF is written, error messages
that name references (field/column/row) and never values.

## Testing strategy

- Pester 5.7.1 pinned, each suite pass in a fresh pwsh process
  (`Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test`),
  per `.vibe/references/testing-patterns.md`.
- New unit suite covering: default unchanged; `_fileName` from `column`/`value`/
  `variable`/`env`/`concat`/`map`/`dateFormat`; `counter` start/pad/increment;
  sanitization cases (separators, `..`, invalid chars, reserved device names,
  empty result, >200 chars, trailing `.pdf`); containment refusal; collision
  error; ambiguous reserved key; all three `-Mapping` input forms.
- Smoke harness `test/test_FillPDF.ps1`: one run with a custom-name mapping
  asserting the produced file names, plus the existing default-name assertions.
- Fixtures stay synthetic (no real PII), referenced relative to `$PSScriptRoot`.

## Boundaries

- Always: sanitize + containment-check every data-derived name before writing;
  clean errors without values; never overwrite the input PDF; outputs only under `-OutputDir`.
- Ask first: changing the default naming rule; adding further reserved keys; a separate `-OutputFileName` CLI parameter.
- Never: `Invoke-Expression` or any evaluation of mapping/data content; subdirectories in output names; writing outside `-OutputDir`; logging resolved names in error messages.

## Success criteria

- [ ] Mapping without `_fileName` produces byte-identical names to today (`test_filled_1.pdf`, …) — asserted by the existing smoke test.
- [ ] `_fileName` with `concat` of column + value + `counter` produces the expected names per row, for path, JSON-string and object `-Mapping` inputs.
- [ ] `counter` honors `start` and `pad` (e.g. `-007`), increments per row, defaults to 1 unpadded.
- [ ] `dateFormat` and `map` work inside `_fileName` exactly as in field entries.
- [ ] Sanitization: a cell value like `a/b\c..d:e` yields a single safe segment; `..` alone, empty result, >200 chars and escaping paths are clean errors (exit 1) naming only the row.
- [ ] Within-run collision → exit 1, no overwrite; earlier-run files still overwrite.
- [ ] Full Pester suite (pinned 5.7.1, fresh process) and the smoke harness pass.
- [ ] ADR 0009 records the decision; help text of `FillPdf.ps1` updated.

## Assumptions I'm making

1. The mapping is the right vehicle (as you proposed); no separate CLI parameter in this feature.
2. One reserved key is enough; its name `_fileName` is acceptable.
3. Composition stays declarative (`concat` + `separator`), no `{placeholder}` template strings.
4. Within-run collisions should fail loudly, not auto-suffix.
5. `counter` may be used in regular field entries too (uniform schema), not only in `_fileName`.

## Open questions

1. Reserved key name: `_fileName` ok, or do you prefer something else (e.g. `__output`, or a nested `"output": { … }` object)?
2. Collision within a run: hard error (proposed) vs. automatic `-2` suffix?
3. `counter` allowed in field entries as well (proposed), or restricted to `_fileName`?
4. Invalid characters in a resolved name: replace with `_` (proposed) vs. hard error?
5. Name longer than 200 chars: hard error (proposed) vs. truncate?

**Answers**

1. Reserved key name `_fileName` is ok
2. Throw an error when a collision within a run happens
3. Allow counter in field entries as well
4. Replace invalid characters with `_`
5. Throw an hard error when the file name is longer than 200 chars