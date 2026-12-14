# ADR 0010: AI knowledge layers — one curated local graph plus layered markdown docs

## Status

Accepted — 2026-12-14 (spec `docs/specs/ai-knowledge-layers-and-graphs.md` accepted with the six
decisions locked at its bottom; implementation tracked in
`docs/plans/ai-knowledge-layers/plan.md`, implemented 2026-12-14)

## Context

- A fresh session could not discover the knowledge artifacts: `AGENTS.md` mapped the `.vibe/`
  config but not `docs/graphs/`, `docs/analyses/` or the gitignored `graphify-out/`. ADRs, plans
  and incident analyses were not linked to each other or to the code they constrain — the
  existing curated graph covered the fill pipeline only, no "why" layer.
- Research verdicts (kept as constraints): local-first and deterministic, no LLM and no network
  in the committed artifacts; no graph server; two graph lifetimes kept distinct (committed
  curated graph vs. ephemeral full-repo graph). Context window is an index to query, not a dump
  to read whole.
- The 2026-12-14 `.vibe/` update (subagent TOML profiles, hooks, delegation rules — see ADR 0011)
  put the delegation mechanics in place; this ADR records the knowledge layer they consume.

## Decision

- **The knowledge layer is layered markdown docs plus one curated, deterministic graphify
  graph.** No second graph, no server.
  - Layer 1 (rules): `AGENTS.md`, extended with a "Knowledge map" section naming
    `docs/graphs/`, `docs/analyses/` and the `graphify-out/` policy (E1).
  - Layer 2 (specs/architecture): `docs/adr/`, `docs/specs/`, `docs/plans/`, and the curated
    graph `docs/graphs/fillpdf-pipeline/` — pipeline nodes plus decision nodes
    (`file_type: "decision"`) for ADR 0001–0011, the accepted specs, the plans and the
    `docs/analyses/ERROR_*` entries, each with `source_file` at the real markdown. Edges:
    `decides` (ADR → code), `implements` (plan → spec/ADR), `diagnoses` (analysis → code),
    `affects`, `supersedes`; community label "Decisions & analyses" (E2, decision 3: one graph,
    no separate `docs/graphs/decisions/`).
  - Layer 3 (source): `FillPdf.ps1`, `functions/*.ps1`, `test/` — covered by the graph and
    direct reads.
  - Layer 4 (errors/analyses): `docs/analyses/ERROR_*/` with probe scripts — read first when
    debugging a known failure mode.
  - Layer 5 (conversation): nothing persisted in the repo; at a task boundary the handoff note
    goes to the session scratchpad only, per `.vibe/references/session-handoff-template.md`
    (E6, decision 5: scratchpad only, no `docs/sessions/`).
- **Drift is enforced via the Pester suite** (E3, decision 4): `test/GraphDrift.Tests.ps1`
  fails when `docs/graphs/fillpdf-pipeline/sources.sha256` (all `functions/*.ps1`,
  `FillPdf.ps1`, `docs/adr/*.md` plus the referenced fixtures) does not match the working tree,
  when coverage is incomplete, or when a graph node's `source_file` no longer exists;
  `tools/Check-GraphDrift.ps1` is the manual pre-commit check with a clean error listing.
- **Per-task load order**: `.vibe/references/ai-workflow.md` — AGENTS.md + `git status`
  (automated by the `session-context` hook) → graph query on the curated graph
  (`graphify query … --graph docs/graphs/fillpdf-pipeline/graph.json`; ephemeral
  `graphify-out/` via `understand-*` for full-repo questions) → read only the ADR/spec/plan
  the graph edges point to → source + tests → `docs/analyses/` first on failure → compact per
  the `context-engineering` skill, task-critical content last (E4).
- **Persona preambles** (E5): "Load first" sections in `.vibe/agents/code-reviewer.md`,
  `security-auditor.md`, `test-engineer.md` name the graph community, ADRs and references to
  read before the review/audit/test work; the TOML profiles keep pointing at the `.md`.
- **`graphify-out/` stays ephemeral**: gitignored, rebuilt per session, never committed. The
  committed graph remains the source of truth and stays deterministic and 0-token — no LLM
  re-extraction into it.
- **Guard tests**: `test/Vibe-Config.Tests.ps1` asserts every path named in the AGENTS.md
  knowledge map, the `.vibe/references/` list and the persona "Load first" sections exists (or
  is gitignored).

## Consequences

- A fresh session can name the graph and the analyses from `AGENTS.md` alone; before changing
  behavior, an agent queries the graph for incoming `decides`/`affects` edges of the touched
  nodes and reads only those ADRs — "why is it built this way" without reading all ADRs.
- A code change that invalidates the graph fails the suite until `build_pipeline_graph.py` is
  re-run and `sources.sha256` refreshed (commands in the graph README; on Windows the rebuild
  needs `PYTHONUTF8=1` so the console can print the `→` labels). Rebuild is deterministic:
  run twice, `graph.json` byte-identical.
- Verified at implementation (2026-12-14): Pester suite green in a fresh pwsh 7.6.10 with
  Pester 5.7.1 pinned (`Vibe-Config.Tests.ps1` 43 passed, `GraphDrift.Tests.ps1` 6 passed);
  tampering one function file fails the drift test with a clean "stale hash" error, restoring
  it passes again; graph rebuild run twice → identical `graph.json` (42→44 nodes after this
  ADR's own nodes were added), `GRAPH_REPORT.md` lists the "Decisions & analyses" community.

## Alternatives

- **Neo4j or any server/cloud-hosted knowledge graph**: rejected — violates local-first;
  operational overhead without query benefit at this repo size (~30 source files).
- **Eduba (chat.eduba.io)**: rejected — a learning/chat tool, not a code knowledge graph.
- **LLM re-extraction into the committed graph**: rejected — the committed graph stays
  deterministic and 0-token; LLM-based extraction is fine only in the ephemeral
  `graphify-out/` layer.
- **Separate decisions graph** (`docs/graphs/decisions/`): rejected (decision 3) — one rebuild
  command stays the source of truth.
- **Drift as a manual pre-commit check only**: rejected (decision 4) — enforced in the Pester
  suite; the manual script is a convenience, not the guard.
- **Handoff notes committed under `docs/sessions/`**: rejected (decision 5) — scratchpad only;
  no PII, no row data in committed files.
- **GitNexus / SQLite-backed git graph** for blast-radius queries ("what breaks if I change X"):
  deferred, not rejected — BACKLOG P4 spike after E2/E3 land (E9); no implementation in this
  cycle.
- **Context7 MCP for live library docs**: optional, online only — for iText/.NET API questions;
  the vendored `lib/` plus the ADRs remain the offline source of truth.
