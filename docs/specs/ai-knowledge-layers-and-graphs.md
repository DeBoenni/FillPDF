# Spec: AI knowledge layers — concrete extension points of the project's knowledge documentation

Status: Accepted — 2026-12-14 (answers locked at the bottom of this file; decision to
be recorded as ADR 0010; implementation tracked in
`docs/plans/ai-knowledge-layers/plan.md` and on hold until the human starts it). The
status table under "Extension points" marks what the 2026-12-14 `.vibe/` update
(subagent TOML profiles, hooks, delegation workflow — see
`docs/specs/delegation-workflow.md`) already put in place.

## Objective

Turn the research on "context layers for AI" and knowledge graphs into concrete,
file-level extension points of FillPDF's existing knowledge documentation, and
define the AI workflow that consumes them.

Ground rules (from the research, kept as constraints):

- **Local-first and deterministic.** The committed knowledge artifacts are built
  without an LLM, without an API key and without network — like the existing
  curated graph (`docs/graphs/fillpdf-pipeline/`, 0 input/output tokens).
- **No graph server.** Neo4j and any cloud-hosted knowledge graph are rejected for
  this project (single-user local CLI tool; a server is operational overhead, not
  value).
- **Two graph lifetimes, kept distinct:** the *committed curated graph*
  (`docs/graphs/`, source of truth, drift-checked) and the *ephemeral full-repo
  graph* (`graphify-out/`, gitignored, rebuilt per session for ad-hoc queries).
- Context window ≠ attention budget: docs are an index the agent queries, not a
  dump it reads whole.

## Current state — the five context layers in this repo

| Layer | Artifact today | Gap |
|---|---|---|
| 1. Rules | `AGENTS.md` (auto-loaded) | Now maps the `.vibe/` config (agents, hooks, delegation) but still does not mention `docs/graphs/`, `docs/analyses/` or the gitignored `graphify-out/` — a fresh session cannot discover the graph or the analyses |
| 2. Specs / architecture | `docs/specs/` (1 accepted), `docs/adr/0001–0009`, `docs/plans/` (4), `docs/graphs/fillpdf-pipeline/` (curated graph: README, graph.json/html, GRAPH_REPORT, `build_pipeline_graph.py`, `sources.sha256`), `docs/pdf-field-types.md`, `docs/testing.md` | ADRs, plans and analyses are not linked to each other or to the code they constrain; the graph covers the pipeline only, no "why" layer |
| 3. Source | `FillPdf.ps1`, `functions/*.ps1`, `test/` | Covered — graph + direct reads |
| 4. Errors / analyses | `docs/analyses/ERROR_setvalue-nre/`, `docs/analyses/ERROR_choice-field-appearance-shift/` (with probe scripts) | Not indexed anywhere; not in the graph; an agent debugging `SetValue` NREs does not find them via AGENTS.md |
| 5. Conversation | Nothing persisted in the repo | `context-engineering` skill defines the "restartable session boundaries" contract, but the repo has no handoff template to fill it |
| Skills / agents | `.vibe/skills/` (20 process skills), `.vibe/agents/` (3 persona `.md` + 3 matching TOML subagent profiles, spawnable by config name; reviewer/auditor report-only), `.vibe/references/` (now incl. `delegation-workflow.md`) | The persona `.md` files still have no "load first" preamble naming the graph community / ADR / reference to read first |
| Config & hooks (added 2026-12-14) | `.vibe/hooks.toml` + `.vibe/hooks/*.ps1` (6 hooks: `session-context`, `pester-after-test-engineer`, `review-verdict-notice`, `guard-shell`, `validate-subagent-spawn`, `guard-git-commit-push`), guarded by `test/Vibe-Config.Tests.ps1` (35 tests, green); delegation rules in `.vibe/references/delegation-workflow.md` + `docs/specs/delegation-workflow.md` (DRAFT) | Hooks enforce mechanics (spawn contract, forbidden commits/shell commands), not which knowledge to load — that is E4/E5 |

## Tool evaluation — verdicts for this project

| Tool | Category | Verdict for FillPDF |
|---|---|---|
| Curated graphify graph (`docs/graphs/fillpdf-pipeline/`) | Local, deterministic code KG (node-link JSON + HTML + report, hand-curated, `sources.sha256` drift detection) | **Keep and extend** — already the committed source of truth; add decision/incident nodes (E2) |
| `graphify-out/` + `graphify`/`understand-*` skills | Ephemeral full-repo graph + query tools | **Keep as ephemeral** (gitignored); session-start ad-hoc queries, never committed (E4 policy) |
| `understand-*` skills (dashboard, explain, diff) | Interactive KG over `graphify-out/` | Keep for "explain this file / this diff" questions |
| Neo4j | Server graph database | **Rejected** — too heavy for a local single-user CLI; violates local-first |
| Eduba / chat.eduba.io | Learning/chat tool | **Rejected** — not a code knowledge graph; wrong category |
| GitNexus / SQLite-backed git graph | Git-native blast-radius queries (`graph.json`) | **Deferred** — candidate for "what breaks if I change X" queries; BACKLOG P4, revisit after E2/E3 land |
| Context7 MCP | Live library docs | **Optional** — for iText/.NET API questions when online; `source-driven-development` skill already covers the discipline |

## Extension points

Each point names the exact target, the change, the consuming workflow and an
acceptance check. Priority order: E1 + E4 first (discoverability + workflow),
then E2 + E3 (graph depth + drift), then E5–E8 (rituals), E9 records the decision.

### Status of the extension points (2026-12-14, after the `.vibe/` update)

| Point | Status |
|---|---|
| E1 | Partially done — AGENTS.md now maps the `.vibe/` config; still missing: `docs/graphs/`, `docs/analyses/`, `graphify-out/` policy |
| E2 | Open |
| E3 | Open — the pattern to copy exists: `test/Vibe-Config.Tests.ps1` guards `.vibe/` the same way |
| E4 | Done 2027-01-01 — step 1 (branch + `git status` at session start) is automated by the `session-context` hook (`hooks.toml` cites "spec E4 step 1"); the load-order reference `.vibe/references/ai-workflow.md` exists and implements the six-step load order plus the `graphify-out/` policy below |
| E5 | Partially done — TOML profiles make the personas spawnable by config name and their instructions say "read the `.md` first"; the `.md` files still lack the project-artifact preamble |
| E6 | Open — `delegation-workflow.md` defines session mechanics, not the handoff artifact |
| E7 | Partially done — BACKLOG gained a "Completed" section with the ADR/spec/plan trail; the header rule for new items is still to add |
| E8 | Open — on acceptance; number to be coordinated with the planned ADR 0011 (delegation workflow, BACKLOG P3) |
| E9 | Deferred (BACKLOG P4) |

### E1 — Knowledge map in AGENTS.md (layer 1)

- **Target:** `AGENTS.md` — extend the `## Layout` block (add `docs/graphs/`,
  `docs/analyses/`, note `graphify-out/` as gitignored ephemeral) and add a short
  "Knowledge map — where AI-relevant docs live" section with one line per
  artifact: curated graph + its README + rebuild command, ADRs, specs, plans,
  analyses, `.vibe/references/`, `.vibe/agents/`.
- **Consumed by:** every session automatically (AGENTS.md is auto-loaded) — this
  is the single highest-leverage change: it makes layers 2 and 4 discoverable.
- **Acceptance:** every path named in AGENTS.md exists; a fresh session can name
  the graph and the analyses directory without being told.

### E2 — One curated graph, extended with the "why" layer (layer 2)

- **Target:** `docs/graphs/fillpdf-pipeline/build_pipeline_graph.py` (extend the
  one existing graph — do **not** create a second graph; one rebuild command
  stays the source of truth). **Decided 2026-12-14 (decision 3):** extend this one
  graph; no separate `docs/graphs/decisions/` graph.
- **Change:** add nodes with `file_type: "decision"` for ADR 0001–0009, the
  accepted spec(s), the four plans and the two `docs/analyses/ERROR_*` entries,
  each with `source_file` pointing at the real markdown. Edges: ADR
  `--decides-->`, plan `--implements-->`, analysis `--diagnoses-->`,
  `--affects-->`, `--supersedes-->`. Give the new nodes a community label
  "Decisions & analyses (ADR / plan / analysis)" in the label function.
- **Consumed by:** before changing behavior in a file, the agent runs a graph
  query (graphify `query` on `graph.json`, or `understand-explain`) for incoming
  `decides`/`affects` edges of that file's node, then reads only those ADR /
  analysis files. Answers "why is it built this way" without reading all 9 ADRs.
- **Acceptance:** rebuild is deterministic (0 tokens); GRAPH_REPORT lists the
  new community; every new node's `source_file` exists.

### E3 — Drift automation for the graph (layers 2–3)

- **Target:** `docs/graphs/fillpdf-pipeline/sources.sha256` (extend to all
  `functions/*.ps1`, `FillPdf.ps1`, `docs/adr/*.md` — not just the current 9
  files), plus a new `tools/Check-GraphDrift.ps1` (verifies the hashes, clean
  error listing stale files) and a new `test/GraphDrift.Tests.ps1` (Pester:
  `sources.sha256` matches the working tree).
- **Decided 2026-12-14 (decision 4):** drift is enforced via the Pester suite — the
  graph-diff drift test fails on a stale graph; `Check-GraphDrift.ps1` is the manual
  pre-commit check.
- **Consumed by:** the Pester suite — a code change that invalidates the graph
  fails the test suite until `build_pipeline_graph.py` is re-run and
  `sources.sha256` refreshed (commands already in the graph README).
- **Acceptance:** tamper with one function file → the new test fails; refresh →
  passes.

### E4 — Session context protocol for this repo (all layers)

- **Target:** new `.vibe/references/ai-workflow.md`.
- **Change:** a short, concrete load order for any FillPDF task:
  1. `AGENTS.md` (auto) + `git status` — current branch, uncommitted work;
  2. identify the touched area → query the curated graph (`GRAPH_REPORT.md`
     community + a `graphify query` on `docs/graphs/fillpdf-pipeline/graph.json`)
     or the ephemeral `graphify-out/` via `understand-*` for full-repo questions;
  3. read the ADRs/spec/plan the graph points to (E2 edges) — not all of them;
  4. read the source files + their tests;
  5. on failure, check `docs/analyses/` **first**, then debug;
  6. compact per the `context-engineering` skill before the window fills;
     task-critical content (current error, active constraint) last.
  Also records the `graphify-out/` policy: ephemeral, gitignored, rebuild per
  session; never commit it; the committed graph lives in `docs/graphs/`.
- **Consumed by:** referenced from the `context-engineering` skill's
  project-specific use and from AGENTS.md (E1); the agent follows it per task.
- **Acceptance:** the reference exists, every command in it runs as written.

### E5 — "Load first" preambles for the personas (agents)

- **Target:** `.vibe/agents/code-reviewer.md`, `security-auditor.md`,
  `test-engineer.md` — add a "Load first" section to each: code-reviewer →
  graph community of the diff + ADRs affecting the touched files
  (`understand-diff` + E2 query); security-auditor →
  `.vibe/references/security-checklist.md` + `docs/analyses/` +
  ADR 0002/0008/0009 (untrusted input, path containment); test-engineer →
  `.vibe/references/testing-patterns.md` + graph nodes of the touched functions.
- **Consumed by:** when spawning a child agent with a persona file, the child
  reads its preamble first — no re-discovery per review.
- **Acceptance:** each persona file names concrete paths that exist.

### E6 — Session handoff template (layer 5)

- **Target:** new `.vibe/references/session-handoff-template.md` implementing the
  `context-engineering` "Restartable Session Boundaries" contract: accepted
  scope/decisions, `git status`, files changed, exact verification commands +
  outcomes, unresolved questions / required approvals.
- **Consumed by:** at a task boundary the agent writes the handoff note to the
  session scratchpad (ephemeral, never committed — no PII, no row data); the
  next session reads it as the top of layer 5 before acting. **Decided
  2026-12-14 (decision 5):** scratchpad only — no `docs/sessions/` in the repo.
- **Acceptance:** template exists; one real handoff note produced per the
  template in a pilot task.

### E7 — Knowledge-trail convention in BACKLOG (layers 2 + process)

- **Target:** `docs/BACKLOG.md` header — add the rule: an item that starts work
  must have `docs/specs/<slug>.md` (DRAFT) + `docs/plans/<slug>/plan.md`; on
  acceptance, the design decision is recorded as an ADR and (if it touches the
  pipeline) a node/edge in the curated graph (E2).
- **Consumed by:** `spec-driven-development` / `planning-and-task-breakdown`
  skills; keeps BACKLOG → spec → plan → ADR → graph one traceable chain.
- **Acceptance:** header text present; the next picked-up BACKLOG item follows
  the chain.

### E8 — Tooling decision ADR (records this spec)

- **Target:** `docs/adr/0010-ai-knowledge-layers.md` (number confirmed, decision 6) —
  written when the accepted spec is implemented. Records: curated local graphify
  graphs + layered markdown docs are the
  knowledge layer; Neo4j/cloud/Eduba rejected (see table above); graphify-out
  ephemeral; GitNexus deferred to BACKLOG.
- **Consumed by:** any future session researching "should we add a graph DB?" —
  the ADR answers it; prevents re-research.
- **Acceptance:** ADR exists, follows the ADR format of 0001–0009.

### E9 — Optional later: blast-radius queries

- GitNexus/SQLite-graph for "what breaks if I change `ConvertTo-FieldMap`"
  (callers, tests, mappings, ADRs). Deferred: only after E2/E3 land, as a
  BACKLOG P4 entry with a spike. Not part of the approved baseline.

## Relationship to the delegation-workflow spec

`docs/specs/delegation-workflow.md` (DRAFT) answers *who does the work* — child agent
vs. separate session vs. main session — and the hooks enforce that contract. This spec
answers *what knowledge each of those agents loads* — layers, graph, handoff. They meet
at the `session-context` hook (E4 step 1) and at the persona preambles (E5): the
delegation spec requires every spawn message to state task + expected report; E5 tells
the spawned persona which graph community / ADR / reference to read for that task. Keep
the two specs separate but cross-linked; do not merge them.

## Rejected / deferred (do not re-litigate without new evidence)

- Neo4j or any server/cloud knowledge graph — violates local-first; operational
  overhead without query benefit at this repo size (~30 source files).
- Eduba (chat.eduba.io) — a learning tool, not a code KG.
- LLM re-extraction into the *committed* graph — the committed graph stays
  deterministic and 0-token; LLM-based extraction is fine only in the ephemeral
  `graphify-out/` layer.
- Context7 MCP for iText docs — optional, only when online; the vendored
  `lib/` + ADRs remain the offline source of truth.

## Open questions for the human (answered 2026-12-14 — decisions below)

1. Approve this spec together with `docs/specs/delegation-workflow.md` — they are
   cross-linked (see above)?
2. E1 remainder: approve the `AGENTS.md` edit adding `docs/graphs/`,
   `docs/analyses/` and the `graphify-out/` policy (it changes the auto-loaded
   instructions)?
3. One graph extended with decision nodes (recommended, E2) vs. a separate
   `docs/graphs/decisions/` graph?
4. E3: enforce drift via the Pester suite (fails on stale graph) or as a manual
   pre-commit check only?
5. E6: handoff notes in the session scratchpad only (recommended) or committed
   under `docs/sessions/` for cross-session visibility?
6. ADR numbering: this spec → ADR 0010, delegation workflow → ADR 0011 (as in
   BACKLOG P3) — confirm?

**Decisions (human, 2026-12-14):**

1. **Both specs approved** — this spec and `docs/specs/delegation-workflow.md`
   together; they stay separate but cross-linked.
2. **E1 remainder approved** — the `AGENTS.md` edit adding `docs/graphs/`,
   `docs/analyses/` and the `graphify-out/` policy is approved.
3. **E2: one graph** — extend the single curated graph with decision nodes; no
   separate `docs/graphs/decisions/` graph.
4. **E3: enforced in the suite** — drift is enforced via Pester; the graph-diff
   drift test is `test/GraphDrift.Tests.ps1` (fails on a stale graph), plus
   `tools/Check-GraphDrift.ps1` for manual checks.
5. **E6: scratchpad only** — handoff notes live in the session scratchpad, never
   committed under `docs/sessions/`.
6. **ADR numbering confirmed** — this spec becomes ADR 0010; the delegation
   workflow becomes ADR 0011 (BACKLOG P3).