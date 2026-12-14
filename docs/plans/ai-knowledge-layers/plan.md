# Implementation Plan: AI knowledge layers (extension points E1–E9)

## Status

**Approved — 2026-12-14; implementation started on the human's explicit go and completed
2026-12-14 (all phase checkboxes below checked off).** Spec:
`docs/specs/ai-knowledge-layers-and-graphs.md` (Accepted 2026-12-14; decisions locked
at the bottom of the file; becomes ADR 0010). Cross-linked spec:
`docs/specs/delegation-workflow.md` (Accepted 2026-12-14; becomes ADR 0011).

This branch (`feature/output-file-name-template`) merges to `master` only after the
AI-workflow extension is finished and a human approves the merge (existing human hold,
commit `285b77e`).

This file is plan and task tracker in one: the checkboxes below are the only progress
record. To resume after a session break: read this file, find the first unchecked task,
load the skill it names.

## Overview

Already in place (committed with this plan, verified 2026-12-14):

- Curated, deterministic pipeline graph: `docs/graphs/fillpdf-pipeline/`
  (23 nodes, `build_pipeline_graph.py`, `sources.sha256` drift file).
- `.vibe/agents/*.toml` subagent profiles (spawn by config name; reviewer/auditor
  report-only), `.vibe/hooks.toml` + 6 hook scripts, delegation rules in
  `.vibe/references/delegation-workflow.md`, all guarded by
  `test/Vibe-Config.Tests.ps1` (35 tests, green in a fresh pwsh with Pester 5.7.1).
- `session-context` hook already automates E4 step 1 (branch + `git status` injected
  at session start).

Remaining work = the open extension points of the spec. Priority: E1 + E4 remainder
(discoverability + workflow), then E2 + E3 (graph depth + drift), then E5–E7
(rituals), E8 records the decision as an ADR, E9 stays deferred.

## Phases

### Phase 1 — E1 remainder: knowledge map in AGENTS.md (approved 2026-12-14, decision 2)

- [x] Add `docs/graphs/`, `docs/analyses/` and the `graphify-out/` policy (ephemeral,
      gitignored, rebuild per session; committed graph lives in `docs/graphs/`) to the
      `## Layout` block and/or a short "Knowledge map" section of `AGENTS.md`
- [x] Extend `test/Vibe-Config.Tests.ps1`: assert every path named in the new
      AGENTS.md section exists
- Verification: Pester suite green (fresh process, Pester 5.7.1 pinned)

### Phase 2 — E4 remainder: `.vibe/references/ai-workflow.md`

- [x] Write the per-task load order: AGENTS.md + `git status` (step 1, already
      automated by the `session-context` hook) → graph query for the touched area
      (`GRAPH_REPORT.md` community + `graphify query` on
      `docs/graphs/fillpdf-pipeline/graph.json`; `graphify-out/` via `understand-*`
      for full-repo questions) → read only the ADR/spec/plan the graph edges point to
      → source + tests → on failure, `docs/analyses/` first → compact per the
      `context-engineering` skill, task-critical content last
- [x] Cross-link `delegation-workflow.md` (who does the work) and this reference
      (what knowledge is loaded); add it to the AGENTS.md `.vibe/references/` list
- [x] Extend `test/Vibe-Config.Tests.ps1`: assert AGENTS.md names the new reference
- Verification: every command in the reference runs as written

### Phase 3 — E2: decision/incident nodes in the one curated graph (decided 2026-12-14, decision 3: single graph, no separate `docs/graphs/decisions/`)

- [x] Extend `docs/graphs/fillpdf-pipeline/build_pipeline_graph.py`: nodes
      (`file_type: "decision"`) for ADR 0001–0009, the accepted spec(s), the plans and
      the `docs/analyses/ERROR_*` entries, each with `source_file` at the real
      markdown; edges `decides`/`implements`/`diagnoses`/`affects`/`supersedes` to
      the constrained functions; community label "Decisions & analyses"
- [x] Rebuild the graph (deterministic, 0 tokens — run twice, `graph.json` identical),
      refresh `sources.sha256`, update the graph `README.md`
- [x] Assert in the drift tests (Phase 4) that every node's `source_file` exists
- Verification: rebuild byte-identical; GRAPH_REPORT lists the new community

### Phase 4 — E3: drift automation (decided 2026-12-14, decision 4: enforced via the Pester suite)

- [x] Widen `docs/graphs/fillpdf-pipeline/sources.sha256` to all `functions/*.ps1`,
      `FillPdf.ps1` and `docs/adr/*.md`
- [x] Add `tools/Check-GraphDrift.ps1` (verify hashes, clean error listing stale files)
- [x] Add `test/GraphDrift.Tests.ps1` — the graph-diff drift test: fails on a stale
      graph (pattern after `Vibe-Config.Tests.ps1`: optional guard so the suite stays
      green in exports without the graph)
- Verification: tamper one function file → test fails; refresh → passes; full
      Pester suite green

### Phase 5 — E5 remainder: "Load first" preambles in the persona `.md` files

- [x] Add a "Load first" section to `.vibe/agents/code-reviewer.md` (diff review +
      graph query for `decides`/`affects` edges of touched files → read those ADRs),
      `security-auditor.md` (`security-checklist.md` + `docs/analyses/` + ADR
      0002/0008/0009), `test-engineer.md` (`testing-patterns.md` + graph nodes of the
      touched functions). The TOML profiles keep pointing at the `.md` — markdown stays
      the single source of truth
- [x] Extend `test/Vibe-Config.Tests.ps1`: each persona `.md` has the section and every
      path it names exists
- Verification: Pester suite green

### Phase 6 — E6: session handoff template (decided 2026-12-14, decision 5: scratchpad only)

- [x] Add `.vibe/references/session-handoff-template.md` implementing the
      `context-engineering` "Restartable Session Boundaries" contract (scope/decisions,
      `git status`, files changed, verification commands + outcomes, open
      questions/approvals); written to the session scratchpad only, never committed
- [x] Pilot on the next task boundary; record the pilot outcome here
- Verification: one handoff note produced per the template
- Pilot outcome (2026-12-14): the handoff note for this implementation run was written to the
  session scratchpad per `.vibe/references/session-handoff-template.md` (scope/decisions,
  plan status, `git status`, files changed, exact verification commands + outcomes, open
  approvals incl. the merge hold). The template worked as written — no field was missing or
  awkward to fill; it stays scratchpad-only, nothing committed under `docs/sessions/`.

### Phase 7 — E7 + E8: trail rule and ADRs

- [x] Add the header rule to `docs/BACKLOG.md`: an item that starts work needs
      `docs/specs/<slug>.md` (DRAFT) + `docs/plans/<slug>/plan.md` first
- [x] Write ADR 0010 for this spec (number confirmed 2026-12-14, decision 6) and let
      the delegation workflow become ADR 0011 (BACKLOG P3 entry)
- Verification: ADRs follow the 0001–0009 format; BACKLOG entries updated

### Phase 8 — E9: deferred

- [x] Add BACKLOG P4 entry: GitNexus/SQLite-graph spike for blast-radius queries
      ("what breaks if I change X") — no implementation in this cycle

## Human gates

1. **Spec approval — PASSED 2026-12-14.** Both specs accepted; the six open questions
   are answered at the bottom of `docs/specs/ai-knowledge-layers-and-graphs.md`
   (E1 approved; one graph for E2; Pester-enforced graph-diff test for E3; scratchpad
   only for E6; ADR 0010/0011 numbering confirmed).
2. **Implementation start — PASSED 2026-12-14.** The human started this plan explicitly;
   Phases 1–8 are implemented and verified (checkboxes below).
3. **Merge gate**: `feature/output-file-name-template` → `master` only after human
   approval (existing hold).

## Verification (standing)

- Pester suite in a fresh pwsh process, Pester 5.7.1 pinned:
  `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"`
  (includes `Vibe-Config.Tests.ps1` and, from Phase 4, `GraphDrift.Tests.ps1`)
- Graph rebuild deterministic: `python docs/graphs/fillpdf-pipeline/build_pipeline_graph.py`
  run twice → identical `graph.json`
- Docs-only phases: every path referenced in AGENTS.md / references / personas exists
  (enforced by `Vibe-Config.Tests.ps1` extensions)
