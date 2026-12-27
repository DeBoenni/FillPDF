# Ideas backlog

<p align="center">
  <a href="BACKLOG.md">English</a> | <a href="de/BACKLOG.md">Deutsch</a>
</p>

Ideas, enhancements and technical improvements under consideration for FillPDF.

## Trail rule: from idea to ADR

When an entry picks up work, it first needs `docs/specs/<slug>.md` (status DRAFT) and
`docs/plans/<slug>/plan.md`. When the spec is accepted, the design decision is recorded as an
ADR under `docs/adr/` and — if it touches the pipeline — as a node/edge in the curated graph
(`docs/graphs/fillpdf-pipeline/`; drift check via `sources.sha256`, see
`test/GraphDrift.Tests.ps1` and `tools/Check-GraphDrift.ps1`). This keeps the chain
BACKLOG → spec → plan → ADR → graph traceable.

## Priority legend

| Level | Marker | Meaning                                                        |
| ----- | ------ | -------------------------------------------------------------- |
| P0 | 🔴 | Blocker – prevents other work or releases |
| P1 | 🟠 | High – large impact, should be implemented next |
| P2 | 🟢 | Medium – valuable, planned |
| P3 | 🟣 | Low – desirable |
| P4 | ⚫ | Someday – deferred, no commitment |

Effort can optionally be appended to the priority marker:

- [P1|S]
- [P2|M]
- [P3|L]
- [P4|XL]

Priority and effort are independent dimensions.

## Priority overview

| Level | Open entries |
| ----- | -----------: |
| P0 | 0 |
| P1 | 0 |
| P2 | 1 |
| P3 | 4 |
| P4 | 1 |

---

## Data & input

Nothing to do

## Logging & diagnostics

Nothing to do

---

## PDF processing

- 🟣 [P3|S] Centered text baseline in choice fields: metrics from the embedded font program
  (hhea resp. OS/2 usWinAscent/usWinDescent) instead of the /FontDescriptor
  - the repair (ADR 0005, plan `docs/plans/choice-field-appearance-repair/plan.md`) reads
    ascent/descent from the /FontDescriptor: BerlinType-Regular 969/−287 yields the
    centering formula +3.506 pt; with hhea/win metrics (1067/−323) exactly +3.1805 pt would
    result — the value PDF editors write (evidence: `out/test_Notenzeugnis_manuellAusgefüllt.pdf`,
    appearance `2 3.1805 Td`)
  - implement only if the FontDescriptor variant does not visually convince; details in the
    plan's “Fixture evaluation” section

---

## CLI & usability

- 🟢 [P2|S] Formulate the error message for missing `-Data` in a format-neutral way
  - `FillPdf.ps1` still names the semicolon-delimited CSV file when `-Data` is missing,
    although XLSX is supported too.
  - Adapt the message to both formats and check it in the smoke test (`test/test_FillPDF.ps1`).

---

## Error handling

- 🟣 [P3|M] Define exceptions more precisely and improve error messages

---

## Documentation

- 🟣 [P3|S] Recreate the `docs/ai-workflow/` visualization pages for vibe-stack 1.0.0
  - The human-only onboarding pages still depict the pre-1.0.0 AI setup: hooks
    `validate-subagent-spawn`, `pester-after-test-engineer`, `review-verdict-notice` and the
    deleted `test/Vibe-Config.Tests.ps1` (current: 7 bash hooks in `.vibe/hooks/*.sh`,
    `test/vibe-config.tests.sh`, 6 personas — see ADR 0014).
  - Human-only task: agents must not read, load or edit these files (AGENTS.md knowledge map).

---

## Technical

- 🟣 [P3] Add the ImportExcel module to lib?

- ⚫ [P4|M] GitNexus/SQLite graph spike for blast-radius queries (“what breaks if I change X?”)
  - spike GitNexus (git-natives, SQLite-backed code graph) as a candidate for reverse
    traversals — only after E2/E3 (decided in ADR 0010), not part of the approved baseline;
    record the outcome as an ADR or backlog note.

---

## Completed

Completed entries are not deleted but moved here — with a reference to the binding
documentation (ADR / spec / plan) in which the decision is recorded.

- Vendored NuGet packages in `lib/` with `Import-iText` → ADR 0001
- XLSX input via the external `ImportExcel` module (first worksheet, `.xlsx` only) → ADR 0003
- Repair of the text baseline in choice fields (`/Ch` appearances after `SetValue`) → ADR 0005,
  plan `docs/plans/choice-field-appearance-repair/plan.md` (completed)
- Supported runtime pinned to pwsh 7.6 LTS (.NET 10), in-process execution → ADR 0006;
  relaxed 2026-12-16 to pwsh 7.6 LTS / 7.7.1+ (.NET 11.0.1+) with exactly .NET 11.0.0
  (pwsh 7.7.0) rejected at startup → ADR 0012, spec
  `docs/specs/pwsh-771-supported-runtime.md`, plan
  `docs/plans/pwsh-771-supported-runtime/plan.md`, green verification experiment
  `docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md`
- Extended mapping syntax: objects for `-Mapping`/`-Data`/`-Variables`, sources
  `column`/`variable`/`env`/`value`/`concat`/`counter` plus `dateFormat`/`separator`/`map` →
  ADR 0007, plan `docs/plans/extended-mapping/plan.md` (completed)
- Custom output file names via the reserved `_fileName` key + `counter` →
  ADR 0009, spec `docs/specs/output-file-name-template.md`, plan
  `docs/plans/output-file-name-template/plan.md` (implemented; merge held until released
  by a human)
- Delegation workflow (when child agent/subagent, when own session; hook enforcement) →
  ADR 0011, spec `docs/specs/delegation-workflow.md`, reference `.vibe/references/delegation-workflow.md`;
  agents (`.vibe/agents/*.toml`) and hooks (`.vibe/hooks.toml`) are covered by
  `test/vibe-config.tests.sh`
- AI knowledge layers (E1–E9): curated graph including decision nodes (ADR/spec/plan/
  analysis), drift check via `sources.sha256`, `ai-workflow.md`, persona preambles,
  handoff template → ADR 0010, spec `docs/specs/ai-knowledge-layers-and-graphs.md`,
  plan `docs/plans/ai-knowledge-layers/plan.md`
- AI assistant system refreshed to vibe-stack 1.0.0 (71 skills, 6 personas, 7 bash hooks,
  bash config guard `test/vibe-config.tests.sh`, `.vibe/manifest.json` inventory) → ADR 0014;
  living docs (AGENTS.md, this backlog, delegation spec, curated graph) updated 2026-12-27
