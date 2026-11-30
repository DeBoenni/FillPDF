# Implementation Plan: Extended mapping — object inputs for `-Mapping`/`-Data`, `-Variables`, per-field sources (BACKLOG P0, „Daten & Eingabe“)

## Status

**Planning — 2026-11-29 (user decision).** New branch `feature/extended-mapping`
cut off `master` @ `da2257d`. The mapping schema was locked in a discussion with
the user on 2026-11-29 (see „Decisions and Human Gates" — do not re-open while
implementing). This feature also carries the date P0: per `docs/BACKLOG.md`
(decision 2026-11-28) the Excel date problem is solved via Option C — per-field
`dateFormat` in the mapping — not via the parked global `-DateFormat`
(`feature/date-format-parameter` @ `7665628`, plan
`docs/plans/date-format-parameter/plan.md`, stays parked).

This file is plan and task tracker in one: the checkboxes below are the only
progress record; there is no separate todo file. Update this section and the
checkboxes as work proceeds, and record probe/test evidence inline under the
task that produced it. To resume after a session break: read this section, find
the first unchecked task, load the skill it names.

Session slicing for executing agents:

- Phases 1–2 in one session — the RED state (the failing tests) must never
  persist across a session boundary or a commit.
- Phases 3–5 in a second session.
- Phase 5 only after the human gate (see Decisions and Human Gates).

## Overview

Today `-Mapping` is a path to a flat JSON file (`PDF field → column name`), and
`-Data` is a path to a CSV/XLSX file. The BACKLOG P0 entries ask for: (1) the
mapping parameter accepting a path *or* an object holding the JSON directly, and
(2) a complex mapping where each entry describes *how* a PDF field gets its
value — from a table column, with a per-field date format, or from runtime
values that are not in the table.

Locked use cases (user scenario: school certificate, confirmed 2026-11-29):

- grades etc. come from the table — plain `"Note Deutsch": "D"`;
- school name / district exist as PowerShell variables in the calling program —
  passed explicitly via `-Variables @{ … }` and referenced as
  `{ "variable": "SchoolName" }`, or an environment variable via
  `{ "env": "DISTRICT" }`;
- per-row values that need computation (e.g. `Vorname + Nachname → Name`) —
  either declaratively via `concat`, or the caller builds a derived data object
  (adds a computed column per row) and passes it as `-Data` with an updated
  mapping, keeping the clean column→field convention for arbitrary logic;
- per-field date format for XLSX date cells — `{ "column": "AusgDatum",
  "dateFormat": "dd.MM.yyyy" }`;
- table values translated to radio/checkbox (`/Btn`) and choice (`/Ch`) states —
  `{ "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }`.

## Locked mapping schema (spec, decided 2026-11-29)

Each mapping value is either a plain string (column shorthand — backward
compatible with every existing mapping) or an object with **exactly one** source
key plus optional modifiers:

| Key | Kind | Example | Meaning |
| --- | --- | --- | --- |
| `column` | source | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | one data-row value |
| `variable` | source | `{ "variable": "SchoolName" }` | one per-run value from `-Variables` |
| `env` | source | `{ "env": "DISTRICT" }` | one process environment variable |
| `value` | source | `{ "value": "Grundschule" }` | one literal from the mapping file |
| `concat` | source | `{ "concat": ["Vorname", "Nachname"], "separator": " " }` | joined parts; each element is a string (column shorthand) or an object with one of `column`/`variable`/`env`/`value` |
| `dateFormat` | modifier | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | invariant-culture format applied to date-typed values only — CSV strings are never reformatted |
| `map` | modifier | `{ "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }` | strict, case-sensitive exact-string translation of the resolved value (PDF name notation for `/Btn`, export values for `/Ch`, e.g. `{ "column": "HJ", "map": { "1": "1.", "2": "2." } }`); a resolved value with no `map` key throws. Composite keys via `concat` + `separator`: `{ "concat": ["Kl", "HJ"], "separator": "|", "map": { "7a|1": "1.", "7a|2": "2." } }` |

Exactly one source key per entry. `dateFormat` + `map` on the same entry is
rejected at validation time.

**Per-field pipeline:** resolve each part → `null` becomes `''` → date-typed
part with `dateFormat` → invariant-culture format → everything else `[string]` →
join parts with `separator` (default: a single space) → if `map` is present,
strict lookup of the joined string (composite keys like `"7a|2"` work via
`concat` + `separator` + `map`) → result goes into the field map →
`Set-PdfFormFields` (unchanged).

Example:

```json
{
  "Schulname":      { "variable": "SchoolName" },
  "Schulbezirk":    { "env": "DISTRICT" },
  "Schulform":      { "value": "Grundschule" },
  "Vorname/n Name": { "concat": ["Vorname", "Nachname"], "separator": " " },
  "Datum":          { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" },
  "Markierfeld 1":  { "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } },
  "Note Deutsch":   "D"
}
```

## Architecture Decisions

1. **Base is `master`, not the parked date branch.** `master` has no
   `ConvertTo-DateString.ps1`, no ADR 0006 and no `-DateFormat` (verified
   2026-11-29 via `git ls-tree`/`git show`). The date helper (invariant culture,
   `DateTime`/`DateTimeOffset` only, everything else `[string]`, `null` → `''`)
   is ported into this branch from `feature/date-format-parameter` @ `7665628`
   as part of Task 2. On this branch the per-field mapping `dateFormat` is the
   **only** date mechanism — the global `-DateFormat` is deliberately not ported
   (master BACKLOG decision 2026-11-28: Option A parked in favor of Option C).
2. **`-Mapping`, `-Variables` and `-Data` each accept: file path | raw JSON
   string | hashtable/PSCustomObject** (detection in that order; a string that is
   neither an existing path nor parseable JSON is a clean error). `-Data` object
   input = array of row objects, or a single object/hashtable meaning one row.
3. **Normalization once per run** in a new function `Resolve-Mapping`
   (`functions/Resolve-Mapping.ps1`): path/JSON/object → validated ordered
   hashtable of field → spec. Validation: exactly one source key per entry;
   unknown keys throw; empty `concat` throws; elements with multiple source keys
   throw; `dateFormat`+`map` together throw; per-field `dateFormat` is
   probe-validated once up front (bad format → exit 1 before any PDF is
   written). Mapping keys are still validated against the PDF's AcroForm fields.
4. **`ConvertTo-FieldMap` keeps its `-FieldToColumn` parameter** (backward
   compatible — existing callers and tests keep working) but each value may now
   be a string or a spec object, and it gains `-Variables`. Per row it runs the
   pipeline above. Missing column/variable/env throws naming only the reference,
   never the value.
5. **`-Data` object input:** rows normalized at load — single object wrapped in
   `@()`; hashtable rows cast via `[pscustomobject]$row` (verified 2026-11-29:
   a hashtable row does not match `$Row.PSObject.Properties[...]`, the cast
   fixes it). `-EncodingName` stays CSV-path-only and is ignored for XLSX paths
   and object input. An empty row collection behaves like a header-only CSV
   (0 PDFs written).
6. **Process isolation (ADR 0004) keeps working with objects.** The relaunch
   can only forward strings, so object parameters are serialized to a JSON
   string and passed *as the parameter value* (inline); the child parses it via
   the same path/JSON detection. Payloads too large for the command line
   (~32k) fall back to a temp JSON file passed via env var (path resolved and
   validated, file deleted after the run). Isolation is never silently
   skipped; in-process callers (`FILLPDF_ISOLATED=1`) may pass live objects
   directly. Verified 2026-11-29: `DateTime` survives the JSON round-trip
   (`ConvertTo-Json` → ISO string → `ConvertFrom-Json` re-hydrates
   `System.DateTime`, both with and without `-AsHashtable`), so per-field
   `dateFormat` keeps working for object input across the child run.
7. **`Set-PdfFormFields` is unchanged.** It still receives a plain
   field→string map; the existing `/Btn` slash-strip applies to `map` output in
   PDF name notation. Its existing tests are the regression guard.
8. **Security (hard rules):** the schema is declarative only — a `"code"`
   property was proposed and **rejected** (2026-11-29): mapping/data files are
   untrusted input and must never reach an evaluator (security checklist item 3,
   no `Invoke-Expression`). Arbitrary logic lives in the calling program and is
   handed over via `-Variables` or a derived `-Data` object. Error messages name
   references (field/column/variable), never values; no value logging; temp
   files under validated paths, cleaned up.
9. **Conventions:** one function per file, approved verbs, `[CmdletBinding()]`,
   German comment-based help like the existing `functions/*.ps1`; 4-space
   indent; `$ErrorActionPreference = 'Stop'` in the script; `-LiteralPath` for
   user-supplied paths; failing-first Pester tests; real iText from `lib/`; temp
   output dirs only, never `out/`.

## Confirmed evidence (2026-11-29, pwsh probes, repo untouched)

- `ConvertFrom-Json` re-hydrates ISO date strings to `DateTime` in both modes:
  `'[{"AusgDatum":"2026-11-27T00:00:00"}]'` → value `-is [datetime]` = True
  (with and without `-AsHashtable`). → per-field `dateFormat` works for object
  input across the isolated child.
- Hashtable row: `$ht.PSObject.Properties['D']` is `$null`; after
  `[pscustomobject]$ht` the lookup works. → row normalization needed.
- A single `[pscustomobject]` is not `[array]` (`-is [array]` = False) → wrap in
  `@()` when normalizing `-Data`.
- `master` tree (2026-11-29): `functions/` has no `ConvertTo-DateString.ps1`;
  `FillPdf.ps1` has no `-DateFormat`; `docs/adr/` ends at 0005.
- `master:docs/BACKLOG.md`: three 🔴 P0 entries under „Daten & Eingabe“
  (mapping parameter path-or-object; komplexeres Mapping; Excel dates as
  `dd.MM.yyyy` — the latter decided 2026-11-28 to be solved by this feature).

## Tasks

### Phase 1 — RED (failing-first tests)

- [x] **Task 1: Add the failing tests on all surfaces** — skill:
  `test-driven-development`
  - New `test/Resolve-Mapping.Tests.ps1`, written now *without* dot-sourcing the
    not-yet-existing function file (precedent: date-format plan Task 1) — every
    `It` fails with „command not found“: path input, raw JSON string input,
    hashtable input, PSCustomObject input; string shorthand → column spec;
    object entries with `column`/`variable`/`env`/`value`/`concat`; validation
    errors (unknown key, two source keys, empty `concat`, `dateFormat`+`map`,
    invalid `dateFormat`); field keys preserved.
  - `test/ConvertTo-FieldMap.Tests.ps1`: extended entries resolve per row —
    `column`, `variable` (from `-Variables`), `env`, `value`, `concat` with
    default separator `' '` and explicit `separator` (incl. `''`), elements as
    string shorthand and as objects; `map` strict lookup (hit, missing key
    throws, case-sensitive); composite `map` via `concat`+`separator`; per-field
    `dateFormat` on a `DateTime` column → invariant format; date-looking CSV
    *string* untouched; `null` → `''`; missing column/variable/env → clean
    error naming the reference only; legacy flat string mappings unchanged
    (existing tests stay green untouched).
  - `test/FillPdf.Tests.ps1` (end-to-end, script run as child process): mapping
    passed as raw JSON string through the isolated relaunch; `-Data` as a JSON
    string; object `-Mapping`/`-Data`/`-Variables` with `FILLPDF_ISOLATED=1`
    in-process; Notenzeugnis fixtures with per-field `dateFormat 'dd.MM.yyyy'`
    → `Datum` in the filled PDF reads back `27.11.2026`; `/Btn` field via `map`
    → `/Yes`; error paths (unknown source key, missing variable, invalid
    `dateFormat`) → exit 1, stderr names the reference, no PDF written.
  - Acceptance: the focused test files fail for the right reasons; all
    pre-existing tests stay green.
  - Verification: `Invoke-Pester -Path ./test -Output Detailed` → RED for the
    new tests only; record counts inline here.
  - Dependencies: none. Files: new `test/Resolve-Mapping.Tests.ps1`,
    `test/ConvertTo-FieldMap.Tests.ps1`, `test/FillPdf.Tests.ps1`. Scope: M.
  - Evidence (2026-11-29, RED run): `Invoke-Pester -Path ./test -Output Detailed` →
    **35 passed / 42 failed / 0 skipped**. All 35 pre-existing tests green; all 42 new
    tests fail for the right reasons: `CommandNotFoundException` for `Resolve-Mapping`
    (17 Its), parameter-binding error for `-Variables` / wrong values for spec entries
    in `ConvertTo-FieldMap` (18 Its), exit 1 + wrong stderr in the e2e tests (7 Its).
    Initially 4 error-path assertions passed in RED because the old
    "mapping file not found" message echoed the inline JSON (containing the reference
    names); tightened to `*unknown key*spalte*`, `*variable ''SchoolName''*`,
    `*invalid dateFormat*`, `*no map entry*` → clean RED 35/42.

### Checkpoint: RED confirmed

- [x] New tests fail with „command not found“ / parameter-binding / wrong
  read-back for exactly the new behavior; pre-existing suite green. Evidence
  (counts) recorded inline: 35 passed / 42 failed, 0 skipped (2026-11-29,
  see Task 1 evidence).

### Phase 2 — GREEN (implementation)

- [x] **Task 2: Implement normalization, pipeline and parameters** — skill:
  `test-driven-development` (GREEN step)
  - New `functions/Resolve-Mapping.ps1` (`Resolve-Mapping -Mapping <object>`,
    German comment-based help, `[CmdletBinding()]`): path | JSON string |
    hashtable | PSCustomObject → validated normalized ordered hashtable; one
    source key per entry; probe-validate each `dateFormat` via the date helper.
  - Port `functions/ConvertTo-DateString.ps1` from
    `feature/date-format-parameter` @ `7665628` (invariant culture;
    `DateTime`/`DateTimeOffset` only; invalid format → clean throw) + dot-source
    it in the test `BeforeAll`s.
  - `functions/ConvertTo-FieldMap.ps1`: keep `-FieldToColumn`, add
    `[System.Collections.IDictionary]$Variables = $null`; per entry run the
    pipeline (resolve parts, `dateFormat` on typed parts, join, strict `map`).
  - `FillPdf.ps1`: `-Mapping`/`-Data` become `[object]`, new `-Variables`
    `[object]`; normalize mapping via `Resolve-Mapping`, variables likewise;
    data dispatch: existing path → CSV/XLSX as today; JSON string → parse rows;
    object → normalize rows (`@()`, `[pscustomobject]` cast for hashtables);
    isolation relaunch serializes object parameters to inline JSON, temp-file +
    env-var fallback above the command-line limit; pass `-Variables` through.
    `Set-PdfFormFields` not modified. Help text updated (`.PARAMETER` for all
    three + `-Variables`).
  - Acceptance: all Phase 1 tests green, incl. the end-to-end runs through the
    isolated child.
  - Verification: `Invoke-Pester -Path ./test -Output Detailed` (full suite) and
    `pwsh -File test/test_FillPDF.ps1` (smoke harness) green.
  - Dependencies: Task 1. Files: `functions/Resolve-Mapping.ps1` (new),
    `functions/ConvertTo-DateString.ps1` (new, ported),
    `functions/Resolve-JsonInput.ps1` (new, shared path|JSON|object detection),
    `functions/ConvertTo-JsonArgument.ps1` (new, isolation serialize/spill helper),
    `functions/ConvertTo-FieldMap.ps1`, `FillPdf.ps1`, test `BeforeAll` lines,
    new `test/ConvertTo-DateString.Tests.ps1` (ported from the parked branch).
    Scope: L — split into 2a (functions) / 2b (FillPdf.ps1 + isolation) if it
    does not fit one session.
  - Evidence (2026-11-29, GREEN run): `Invoke-Pester -Path ./test -Output Detailed` →
    **87 passed / 0 failed / 0 skipped** (35 pre-existing + 42 Task-1 + 10 ported
    ConvertTo-DateString). `pwsh -File test/test_FillPDF.ps1` → exit 0, all checks passed.
    Manual e2e (temp dir, object `-Data` row 25 of the Notenzeugnis XLSX + object
    `-Mapping` with per-field `dateFormat`/`variable`/`env`/`concat`/`map` + `-Variables`,
    through the real isolated child): exit 0, `Datum`='27.11.2026', `Schule`='Grundschule
    am Manualweg' (from -Variables), `Bezirk` from env, `Vorname/n Name` concatenated,
    `Beiblatt`='nein' via map, 0 leftover `fillpdf-payload-*` files.

### Checkpoint: GREEN confirmed

- [x] Full suite green; smoke harness green; manual end-to-end run (object
  `-Data` + `-Variables` + extended mapping on the Notenzeugnis fixtures into a
  temp dir) shows `Datum` = `27.11.2026`, school name from `-Variables`,
  `Vorname/n Name` concatenated. Evidence recorded inline: 87/0/0 Pester,
  smoke exit 0, manual e2e values listed under Task 2 (2026-11-29).

### Phase 3 — Hardening tests

- [x] **Task 3: Edge cases and hardening** — skill: `test-driven-development`
  - Empty `-Data` object → 0 PDFs, clean „Done: 0“; single object `-Data` →
    exactly 1 PDF; hashtable rows; `-Data` JSON string; `DateTime` in object
    `-Data` formatted per-field *through the isolated child* (JSON round-trip);
    invariant-culture proof (switch `CurrentCulture` to `de-DE`, `dd/MM/yyyy`
    → `27/11/2026`); missing env var → clean error; `map` case-sensitivity;
    `separator: ""`; `concat` with `variable`/`env`/`value` elements; temp-file
    fallback unit test (serialize helper with a payload above the inline
    threshold); temp file is deleted after the run.
  - Acceptance: all green; no skipped tests.
  - Verification: `Invoke-Pester -Path ./test -Output Detailed`.
  - Dependencies: Task 2. Files: the test files. Scope: M.
  - Evidence (2026-11-29): `Invoke-Pester -Path ./test -Output Detailed` →
    **97 passed / 0 failed / 0 skipped** (87 + 10 new: 3 ConvertTo-JsonArgument,
    1 de-DE invariant-culture, 6 e2e: missing env var, empty `-Data` → Done: 0,
    single-object `-Data` → 1 PDF, hashtable rows, DateTime via isolated child,
    oversized-mapping spill + cleanup). Smoke harness exit 0. Two findings fixed
    along the way: `'[]'` parses to `$null` (empty rows now detected via the raw
    string), and `SetEnvironmentVariable(name, $null)` leaves an empty inherited
    entry on Windows (test uses a random unset name; unset → clean error, verified).

### Phase 4 — Documentation (Definition of Done)

- [x] **Task 4: ADR 0007, BACKLOG, AGENTS.md, README, smoke harness** — skill:
  `documentation-and-adrs`
  - New `docs/adr/0007-extended-mapping-schema.md` in the 0001–0005 style
    (Status/Context/Decision/Consequences/Alternatives): locked schema, sources
    and modifiers, pipeline order, path|JSON|object inputs, inline-JSON +
    temp-file forwarding across ADR 0004, `-Data` objects, `Set-PdfFormFields`
    unchanged, no `code` property (rejected — untrusted input is never
    evaluated), strict `map`, per-field `dateFormat` as sole date mechanism on
    this branch.
  - `docs/BACKLOG.md`: annotate the three P0 entries with this feature + ADR
    0007 (removal and P0-count fix only at the Phase 5 gate, with approval).
  - `AGENTS.md`: layout listing for `Resolve-Mapping.ps1` /
    `ConvertTo-DateString.ps1`; conventions bullets (mapping schema, path | JSON
    | object inputs, `-Variables`, isolation serialization, no code evaluation);
    example command with an extended mapping.
  - `README.md`: parameter rows for `-Variables`, object forms of
    `-Mapping`/`-Data`; mapping-schema section with the example above; functions
    table rows; error-table rows.
  - [x] **German usage documentation:** the README (German) now covers the parameters
    (`-Template`, `-Data`, `-Mapping`, `-Variables`, …) in the parameter table, the mapping
    schema with the example table (sources, `dateFormat`, `map`, `concat`, pipeline) in
    „Erweitertes Mapping (ADR 0007)“, and the extended error table.
  - `test/test_FillPDF.ps1` (smoke harness): add a run with a JSON-string
    mapping and an extended mapping fixture (new synthetic
    `test/test-mapping/template_mapping_extended.json` + data) asserting field values
    read back.
  - Verification: DoD checklist (`.vibe/references/definition-of-done.md`)
    walked; help reviewed against `functions/Import-iText.ps1`.
  - Dependencies: Tasks 2–3. Files: `docs/adr/0007-*.md`, `docs/BACKLOG.md`,
    `AGENTS.md`, `README.md`, `test/test_FillPDF.ps1`, new fixture files.
    Scope: M.
  - Evidence (2026-11-29): ADR 0007 written (Status/Context/Decision/Consequences/Alternatives,
    incl. rejected `"code"` property); BACKLOG P0 entries annotated "umgesetzt", NOT removed
    (gated); AGENTS.md layout/conventions/example updated; README parameter table (+`-Variables`),
    mapping-schema section (DE), error table, functions table, fixtures, ADR list updated;
    smoke harness gained extended-mapping runs (fixture file + raw JSON string) with read-back
    assertions — `pwsh -File test/test_FillPDF.ps1` exit 0, all checks passed; full suite
    97 passed / 0 failed. Security review vs `.vibe/references/security-checklist.md`: no
    Invoke-Expression (grep-verified), errors name references only (test-asserted), spill
    temp file random-named/resolved/deleted by child+parent, env payload only for unbound
    params, outputs confined to -OutputDir, fixtures synthetic.

### Phase 5 — Ship (human gate)

- [x] **Task 5: Present evidence, commit only with approval** — evidence presented to the user 2026-11-29 (suite 97/0/0, smoke exit 0 incl. extended-mapping runs, manual e2e values under Task 2). User approved: **commit now** (`54920ab` on `feature/extended-mapping`, 19 files, +1936/−110), **BACKLOG P0 entries stay annotated** (no removal, P0 count unchanged), **no merge / no branch deletion** (separate decision).
  - Update (2026-11-30, user decision): branch merged to `master` (fast-forward to
    `5e87256`, incl. the user's cleanup commit on the feature branch) and pushed;
    merge-fallout fix committed (`filled_25` → `filled_1`, map keys `Yes`/`Off`);
    suite 97/97 + smoke green on merged master. Feature branch kept, not deleted. Verification on the committed tree: `git status` clean, `Invoke-Pester -Path ./test` → 97 passed / 0 failed / 0 skipped, `pwsh -File test/test_FillPDF.ps1` → exit 0, all checks passed. — skill:
  `git-workflow-and-versioning`
  - Human gate first: present the GREEN evidence (suite + smoke + manual
    end-to-end) and the full diff; commit only after approval.
  - Atomic commit(s) on `feature/extended-mapping` with the Vibe trailer, style
    of the previous feature commits.
  - BACKLOG P0 entry removal and P0 count fix only with explicit approval.
  - Merge to `master` and branch deletion are a separate, explicit decision.
  - Verification: after the commit, `git status` clean; full suite and smoke
    harness re-run on the committed tree.
  - Dependencies: Tasks 1–4 and the approval. Scope: S.

## Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Inline JSON exceeds the ~32k command-line limit in the isolation relaunch | Child process fails to start | Temp-file + env-var fallback above the threshold; unit test on the serialize helper; e2e test through the child |
| JSON round-trip loses .NET types | Per-field `dateFormat` silently stops working for object input | Verified 2026-11-29: `DateTime` re-hydrates via `ConvertFrom-Json`; e2e test asserts a formatted date through the isolated child |
| Hashtable rows break the column lookup | „column not found“ on valid input | `[pscustomobject]` cast at normalization (verified); test with hashtable rows |
| Isolation relaunch drops/mangles object parameters | Silent wrong output | Serialize to JSON string before building child args; e2e tests pass objects and JSON strings through the real child process |
| Backward incompatibility for existing flat mappings / `ConvertTo-FieldMap` callers | Existing users break | String values keep the exact old meaning; `-FieldToColumn` name kept; existing tests must stay green untouched |
| `Set-PdfFormFields` leaks changes | Regression in the filling stage | Not modified; its existing tests are the regression guard |
| Security: mapping evaluated as code | Arbitrary code execution from an untrusted file | `"code"` property rejected; declarative schema only; no `Invoke-Expression`; security checklist item 3 |
| Error messages leak field/variable values | PII in stderr/logs | Errors name references only — test-asserted; no value logging |
| Temp files left behind or path injection | Orphan files / writing outside intended dir | Temp file in system temp with random name, path resolved, deleted in `finally`; env var carries only the path |
| Culture-dependent date output | Wrong format on other machines | Invariant culture + `de-DE` CurrentCulture test |
| `master` lacks the date helper | Per-field `dateFormat` has nothing to call | Port `ConvertTo-DateString.ps1` from `feature/date-format-parameter` @ `7665628` in Task 2 with unit tests |
| Empty `-Data` object | Confusing "0 PDFs" | Same behavior as header-only CSV today; documented; test |

## Decisions and Human Gates

Decisions (locked with the user, 2026-11-29 — do not re-open while
implementing):

- Mapping value = plain string (column shorthand, backward compatible) or an
  object with exactly one of `column` / `variable` / `env` / `value` / `concat`.
- `concat` elements: string = column shorthand, or single-source object;
  default `separator` = one space; composite `map` keys = parts joined by
  `separator`.
- `map` is strict and case-sensitive (exact string equality); a resolved value
  with no `map` key throws.
- `dateFormat` + `map` on the same entry is rejected at validation.
- Per-field `dateFormat` (invariant culture, `DateTime`/`DateTimeOffset` only,
  CSV strings untouched) is the sole date mechanism on this branch; the parked
  global `-DateFormat` is not ported.
- `-Mapping`, `-Variables`, `-Data` each accept path | raw JSON string |
  hashtable/PSCustomObject; `-Data` objects = row array or single row;
  hashtable rows normalized via `[pscustomobject]` cast; `-EncodingName` stays
  CSV-path-only.
- Across the ADR 0004 relaunch, objects are forwarded as inline JSON strings;
  oversized payloads via temp file + env var; isolation is never silently
  skipped; `FILLPDF_ISOLATED=1` callers may pass live objects.
- No `"code"` property, ever — untrusted mapping/data input is never evaluated.
  Arbitrary per-row logic goes into a caller-built derived `-Data` object.
- `Set-PdfFormFields` unchanged; AcroForm field-name validation unchanged.
- Feature branch off `master` (`feature/extended-mapping` @ `da2257d`).

Human gates (blocking; approval is never assumed):

- BACKLOG P0 removal / P0-count fix (Task 4/5): only with explicit approval;
  otherwise keep the entries annotated with the fix and ADR 0007.
- Ship (Task 5): present evidence and diff; commit only after approval
  (Definition of Done: human approval before merge/commit). Merge to `master`
  and branch deletion remain a separate, explicit decision.
