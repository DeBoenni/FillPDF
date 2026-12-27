# Spec: Delegation workflow — subagents vs. sessions in this project

Status: Accepted — 2026-12-14 (decisions recorded at the bottom of this file; decision to be recorded as ADR 0011, see BACKLOG P3)

## Objective

Codify when FillPDF work is delegated to a child agent / TOML subagent inside the current
session, and when it gets its own session (`start_session`, own worktree/branch/PR), so that
sessions stay predictable, reviews happen before merge, and costs stay proportional.

## Decision rule (normative)

1. Work that needs its own branch, PR, or test run, or must outlive the current session →
   `start_session` (`new_worktree` when it edits files this session also touches;
   `attached` when it is a part of this session's task, `detached` when it should outlive it).
2. Subtasks, codebase searches and reviews within the current change → child agent in the
   current session: built-in `explore` for read-only searches (keep only the answer),
   persona subagents (`code-reviewer`, `security-auditor`, `test-engineer`, `delegate-worker`,
   `comment-hunter`, `interrogator` — spawned by config name, defined in `.vibe/agents/*.toml`)
   for work that must return a report.
3. Single coherent changes, small edits, questions, reviews of small diffs → no
   delegation; stay in the main session.

## Constraints

- Personas never invoke other personas; the main session fans out and merges reports.
- Subagents only narrow the session's tools/permissions; reviewer/auditor profiles are
  report-only (`write_file`/`edit` disabled, shell pinned to `ask`).
- Max 32 sessions per turn; attached sessions cannot start sessions (one nesting level).
- Hooks fail open; only tool-boundary violations can be denied, not judgment calls.

## Enforcement mapping (already in place)

| Rule | Mechanism |
|---|---|
| Only defined subagents spawnable; spawn message must state task + report | spawn by config name only (the `validate-subagent-spawn` hook was removed in vibe-stack 1.0.0) |
| No forbidden staged files, no push to master | `guard-git-commit-push` hook |
| No force push / `lib/` writes / `iex` / `Install-Module` / `rm -rf` of the tree | `guard-shell` hook; `lib/` writes also denied by `guard-file-write` |
| Pester runs after `test-engineer` turns | `run-tests-after-test-engineer` hook |
| Fast checks run once per main-agent turn | `run-fast-checks` hook |
| Config stays consistent (agents ↔ personas ↔ hooks ↔ docs) | `test/vibe-config.tests.sh` (bash, 49 tests) |

Enforcement mapping refreshed 2026-12-27 for vibe-stack 1.0.0 (bash hooks in `.vibe/hooks/*.sh`).
| Documentation | `AGENTS.md` (auto-loaded), `.vibe/references/delegation-workflow.md` |

## Acceptance

- `.vibe/references/delegation-workflow.md` exists and matches the hooks in `.vibe/hooks.toml`.
- `test/vibe-config.tests.sh` passes (49 tests) via `bash test/vibe-config.tests.sh`.
- Every hook command in `hooks.toml` references an existing script (also asserted by the test).

## Decisions on the open questions (human, 2026-12-14)

1. **40-character spawn-message floor: kept.** It is a heuristic floor, not a measured
   threshold: long enough to force one concrete sentence naming the task and the expected
   report (≈ 6–10 words, ~40–100 chars; e.g. "Audit `ConvertTo-SafeOutputPath` for path
   traversal and report findings."), while reflex delegations like "do it" (5 chars) stay
   below it. A passing spawn message is one task + one report — tens to a few hundred
   characters, never a paragraph. Message size does **not** decide subagent vs. session:
   scope and lifetime do (own branch/PR/test run, must outlive the session → session).
   When a spawn brief grows into a multi-part plan with acceptance criteria, that is the
   signal the work is a feature: write `docs/specs/` + `docs/plans/` and use a session in
   its own worktree.
2. **Pushes to `master` are denied outright.** This is already the implemented behavior of
   the `guard-git-commit-push` hook (any `git push` whose refspec contains `master`,
   including `HEAD:master`); recorded here as normative, not just force pushes.
3. **Promotion path:** this spec becomes ADR 0011 once the agents and hooks are confirmed
   to work generally — they are covered by `test/Vibe-Config.Tests.ps1` (35 tests, green in a
   fresh pwsh process with Pester 5.7.1). The workflow will be further exercised in
   future feature cycles, and the ADR will be reviewed if those cycles surface problems.
