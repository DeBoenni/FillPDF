# ADR 0009: Custom output file names via the mapping — reserved key `_fileName` + `counter` source

## Status

Accepted — 2026-12-08 (spec approved with answers recorded at the bottom of
`docs/specs/output-file-name-template.md`; plan: `docs/plans/output-file-name-template/plan.md`)

## Context

- Until now `FillPdf.ps1` hardcoded the output name per row:
  `'{0}_filled_{1}.pdf' -f $templateFileName, $rowIndex`. Users want per-row names
  composed of fixed texts, table columns, per-run values and an ascending counter,
  e.g. `Nachname_Vorname-001.pdf` (spec user story in
  `docs/specs/output-file-name-template.md`).
- The name is resolved from CSV/XLSX cells, so it is untrusted input and must be
  sanitized and containment-checked before any write
  (`.vibe/references/security-checklist.md`); error messages must never echo resolved
  values (they may be PII).
- The mapping schema of ADR 0007 already provides composable, declarative entries
  (`column`/`variable`/`env`/`value`/`concat` + `dateFormat`/`separator`/`map`); the
  feature reuses it instead of inventing a template syntax.

## Decision

- **Reserved top-level mapping key `_fileName`.** Its value is a normal ADR 0007 entry
  (plain string = column shorthand, or an object with exactly one source key plus
  modifiers). `Resolve-Mapping` removes it from the parsed entries *before* field
  validation, validates it through the same per-entry code path, and moves it into an
  optional `[ref]` out parameter `-FileNameSpec`; the return type stays the ordered
  field→spec hashtable, so existing callers are unaffected. All three `-Mapping` input
  forms (path | raw JSON string | object) work unchanged. Without `-FileNameSpec`, a
  mapping containing `_fileName` is a clean error.
- **New source key `counter`**, valid in every mapping entry (fields and `_fileName`,
  also as a `concat` element). Value: an integer (`"counter": 5` → start at 5) or an
  object `{ "start": <int>, "pad": <int> }` (defaults `start = 1`, `pad = 0`, `pad >= 0`
  enforced; unknown keys rejected). Resolved value = `start + rowIndex - 1`,
  zero-padded to `pad` digits when `pad > 0`. `ConvertTo-FieldMap` gains an optional
  `-RowIndex` (`[object]$RowIndex = $null` — an `[int]` default `$null` would silently
  become 0); resolving `counter` without `-RowIndex` throws a clean error naming the
  field. `FillPdf.ps1` always passes the 1-based row index, so default `counter`
  matches today's row numbering.
- **`functions/ConvertTo-SafeOutputPath.ps1`** (`ConvertTo-SafeOutputPath -OutputRoot
  <resolved> -Name <resolved name>`) applies, in order: trim leading/trailing
  whitespace and dots; split on `/` and `\` (`..` segments → `_`) and replace every
  char of the fixed Windows invalid-name set (control chars 0-31 plus `:` `\` `/` `*`
  `?` `"` `<` `>` `|`) with `_` — deliberately not
  `[System.IO.Path]::GetInvalidFileNameChars()`, which is platform-dependent (on
  Linux only `\0` and `/`) and let `:` survive sanitization off Windows (CI fix); append `_` to Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`,
  `COM1-9`, `LPT1-9`, also with extension); empty remainder → throw; name part over
  200 chars → throw (no truncation); strip a trailing `.pdf` (case-insensitive) and
  append `.pdf` exactly once; join under `-OutputRoot`, make absolute, and verify via
  `GetRelativePath` that the result stays under the root (defense in depth, e.g.
  against NTFS alternate data streams). All error messages are static — never the
  resolved name.
- **`FillPdf.ps1` wiring:** after `Resolve-Mapping`, a `_fileName` spec *plus* a
  template field literally named `_fileName` is an ambiguity error. Per row, the spec
  is resolved via `ConvertTo-FieldMap` with a single-entry map
  (`@{ '_fileName' = $fileNameSpec }`, with `-Variables` and `-RowIndex`), so
  `concat`/`separator`/`dateFormat`/`map` all work in file names; the one value goes
  through `ConvertTo-SafeOutputPath`; the per-row call is wrapped so name errors are
  prefixed `row <n>:` without echoing the value. A `HashSet[string]`
  (`OrdinalIgnoreCase`) tracks the run's output paths; a duplicate throws
  `row <n>: output file name collision …` (exit 1, no overwrite within a run). Files
  from earlier runs keep the documented overwrite behavior. Without `_fileName`, the
  name is `'{0}_filled_{1}.pdf'` byte-identical to before. Field resolution also gets
  `-RowIndex`. `Set-PdfFormFields` is unchanged.
- Composition stays declarative (`concat` + `separator`); the mapping is never
  evaluated (no `"code"` property, no `Invoke-Expression`).

## Consequences

- Positive: one mapping entry controls all output names of a run; `Mustermann_Max-001.pdf`
  style names work for path, JSON-string and object `-Mapping` inputs; sanitization,
  length cap, extension normalization and containment are enforced centrally before
  any write; within-run collisions fail loudly instead of silently overwriting.
- Backward compatible: mappings without `_fileName` produce byte-identical names
  (`test_filled_1.pdf`, …) — guarded by the existing smoke assertions.
- Suite: 142 passed / 0 failed / 0 skipped (Pester 5.7.1, fresh process, pwsh 7.7.0);
  smoke harness green incl. custom-name runs; evidence recorded in the plan.
- The success message still prints the output path (pre-existing behavior); only
  *error* messages are value-free. Custom names therefore appear on stdout of a
  successful run — acceptable, the files themselves carry those names in `-OutputDir`.

## Alternatives

- **`{placeholder}` template strings** (e.g. `"{Nachname}_{Vorname}-{counter:000}"`):
  rejected — a second, stringly-typed syntax next to the ADR 0007 entry schema;
  `concat` + `separator` already covers composition declaratively.
- **Separate `-OutputFileName` CLI parameter**: rejected for this feature (spec
  boundary "ask first") — the mapping is the single place that describes the run.
- **Automatic `-2` suffix on within-run collision**: rejected (spec answer 2) — silent
  renames hide data problems; hard error + `counter` is explicit.
- **Truncate names over 200 chars**: rejected (spec answer 5) — truncation risks
  collisions; hard error instead.
- **Hard error on invalid characters instead of replacing with `_`**: rejected (spec
  answer 4) — replace keeps runs working; containment check still refuses escapes.
- **Subdirectories in output names**: rejected — outputs stay single segments directly
  under `-OutputDir`.
