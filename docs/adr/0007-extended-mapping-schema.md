# ADR 0007: Extended mapping schema — object inputs for `-Mapping`/`-Data`/`-Variables`, per-field sources

## Status

Accepted — 2026-11-29 (schema locked with the user; plan: `docs/plans/extended-mapping/plan.md`)

## Context

- The BACKLOG P0 entries under „Daten & Eingabe“ (`docs/BACKLOG.md`) ask for: the
  `-Mapping` parameter accepting a path *or* an object holding the JSON directly; a
  complex mapping where each entry describes *how* a PDF field gets its value (table
  column, per-field date format, runtime values not in the table); Excel date cells
  written as `dd.MM.yyyy` (decided 2026-11-28 to be solved via per-field `dateFormat`
  in the mapping — Option C — not via the parked global `-DateFormat` on
  `feature/date-format-parameter` @ `7665628`); translation of table values to
  radio/checkbox and choice states.
- User scenario (school certificate, confirmed 2026-11-29): grades come from the
  table; school name/district exist as PowerShell variables or environment variables
  in the calling program; per-row values like `Vorname + Nachname → Name` are either
  declared via `concat` or computed by the caller into a derived `-Data` object.
- Security: mapping and data files are untrusted input (`.vibe/references/security-checklist.md`,
  item 3) — they must never reach an evaluator. A `"code"` property was proposed and
  **rejected** (2026-11-29): the schema is declarative only, no `Invoke-Expression`.

## Decision

- **Mapping schema** (each mapping value is a plain string — column shorthand,
  backward compatible — or an object with **exactly one** source key plus optional
  modifiers):

  | Key | Kind | Example | Meaning |
  | --- | --- | --- | --- |
  | `column` | source | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | one data-row value |
  | `variable` | source | `{ "variable": "SchoolName" }` | one per-run value from `-Variables` |
  | `env` | source | `{ "env": "DISTRICT" }` | one process environment variable |
  | `value` | source | `{ "value": "Grundschule" }` | one literal from the mapping file |
  | `concat` | source | `{ "concat": ["Vorname", "Nachname"], "separator": " " }` | joined parts; each element is a string (column shorthand) or an object with one of `column`/`variable`/`env`/`value` |
  | `dateFormat` | modifier | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | invariant-culture format applied to date-typed values only — CSV strings are never reformatted |
  | `separator` | modifier | `{ "concat": […], "separator": "|" }` | join separator, default one space (may be `""`) |
  | `map` | modifier | `{ "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }` | strict, case-sensitive exact-string translation of the resolved value (PDF name notation for `/Btn`, export values for `/Ch` — valid values per field type: [pdf-field-types.md](../pdf-field-types.md)); composite keys via `concat` + `separator` (e.g. `"7a|2"`) |

  `dateFormat` + `map` on the same entry is rejected at validation time. Unknown keys,
  zero/multiple source keys and empty `concat` throw. Each `dateFormat` is
  probe-validated once up front (bad format → exit 1 before any PDF is written).

- **Per-field pipeline** (in `ConvertTo-FieldMap`, per mapping entry): resolve each
  part → `null` becomes `''` → date-typed part with `dateFormat` → invariant-culture
  format (helper `ConvertTo-DateString`, ported from `feature/date-format-parameter`
  @ `7665628`) → everything else `[string]` → join parts with `separator` → if `map`
  is present, strict case-sensitive lookup of the joined string (miss throws) →
  result goes into the field map → `Set-PdfFormFields` (unchanged; its `/Btn`
  slash-strip applies to `map` output in PDF name notation).

- **`-Mapping`, `-Variables` and `-Data` each accept: file path | raw JSON string |
  hashtable/PSCustomObject** (detection in that order; a string that is neither an
  existing path nor parseable JSON is a clean error naming only the parameter).
  Shared detection lives in `functions/Resolve-JsonInput.ps1`; mapping
  normalization+validation once per run in `functions/Resolve-Mapping.ps1` (ordered
  hashtable of field → spec; `map` normalized to an Ordinal-comparer hashtable).
  `-Data` object input = array of row objects or a single object (one row);
  hashtable rows are cast via `[pscustomobject]` so `$Row.PSObject.Properties[…]]`
  works. An empty row collection writes 0 PDFs ("Done: 0"); CSV/XLSX paths keep
  their existing no-rows error. `-EncodingName` stays CSV-path-only.

- **Process isolation (ADR 0004) keeps working with objects**: the relaunch can only
  forward strings, so object parameters are serialized to JSON and passed *as the
  parameter value* (inline) via `functions/ConvertTo-JsonArgument.ps1`. Payloads
  above the inline limit (30000 chars, under the ~32k command-line limit) spill to a
  temp JSON file whose path travels in the env var `FILLPDF_JSON_<PARAMETER>`; the
  child resolves and validates the path, reads and deletes the file, and the parent
  removes file and env var in `finally`. Isolation is never silently skipped;
  in-process callers (`FILLPDF_ISOLATED=1`) may pass live objects directly.
  `DateTime` survives the JSON round-trip (`ConvertFrom-Json` re-hydrates it), so
  per-field `dateFormat` keeps working for object input across the child.

- **`Set-PdfFormFields` is unchanged**; AcroForm field-name validation is unchanged.
  `ConvertTo-FieldMap` keeps `-FieldToColumn` (values may be string or spec) and
  gains `-Variables`.

- **Per-field `dateFormat` is the only date mechanism on this branch**; the parked
  global `-DateFormat` is deliberately not ported.

- **Error messages name references only** (field/column/variable/env/format), never
  resolved values; no value logging; temp files under the system temp dir with random
  names, deleted after the run.

## Consequences

- Positive: all locked use cases work — table values, `-Variables`, env vars,
  literals, `concat`, per-field date format for XLSX dates (`Datum` reads back
  `27.11.2026` on the Notenzeugnis fixtures), strict `map` to `/Btn`/`/Ch` states —
  with path, JSON-string and object inputs, in-process and across the isolated child
  (suite 97/97, smoke harness green; evidence in the plan).
- Backward compatible: plain string mappings behave exactly as before; existing
  `ConvertTo-FieldMap` callers keep working; CSV behavior unchanged (strings are
  never reformatted).
- The mapping is slightly more verbose for simple cases; that is the price of one
  declarative schema covering all sources.
- Arbitrary per-row logic stays in the calling program (derived `-Data` object or
  `-Variables`) — by design, because untrusted input is never evaluated.

## Alternatives

- **Global `-DateFormat` parameter** (Option A, implemented and parked on
  `feature/date-format-parameter` @ `7665628`, ADR 0006): rejected for this branch —
  one global format cannot serve fields with different needs; parked per BACKLOG
  decision 2026-11-28 in favor of per-field `dateFormat` (Option C).
- **`"code"` property in mapping entries** (evaluate caller-supplied code per field):
  rejected 2026-11-29 — mapping/data files are untrusted input and must never reach
  an evaluator (security checklist item 3, no `Invoke-Expression`).
- **Keeping `-Mapping`/`-Data` path-only and requiring the caller to write temp
  files**: rejected — object/JSON-string inputs remove that boilerplate and keep the
  isolation relaunch string-based.
- **Reformatting every value with a date format when it looks like a date**: rejected —
  type-based detection only (`DateTime`/`DateTimeOffset`); CSV strings pass through
  unchanged, so CSV output cannot change.
