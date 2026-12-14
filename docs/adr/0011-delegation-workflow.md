# ADR 0011: Delegation workflow — child agents / TOML subagents vs. separate sessions

## Status

Accepted — 2026-12-14 (spec `docs/specs/delegation-workflow.md` accepted with the decisions
locked at its bottom; former BACKLOG P3 entry, now completed)

## Context

- FillPDF work can be delegated through two mechanisms with different lifetime, isolation and
  cost: a child agent / TOML subagent inside the current session (dies with it, shares the
  checkout) and a separate `start_session` (own worktree/branch/PR or `current_checkout`,
  survives the session when detached). Without a rule, delegation is unpredictable: reflex
  subagent spawns, work that must outlive the session placed in a child, unreviewed merges.
- The 2026-12-14 `.vibe/` update shipped the mechanics: persona TOML profiles in
  `.vibe/agents/`, six hooks in `.vibe/hooks.toml` + `.vibe/hooks/`, guarded by
  `test/Vibe-Config.Tests.ps1`.

## Decision

- **Decision rule (normative):**
  1. Work that needs its own branch, PR or test run, or must outlive the current session →
     `start_session` (`new_worktree` when it edits files this session also touches; `attached`
     when it is part of this session's task, `detached` when it should outlive it).
  2. Subtasks, codebase searches and reviews within the current change → child agent in the
     current session: the built-in `explore` for read-only searches (keep only the answer in
     the main context), the persona subagents `code-reviewer` / `security-auditor` /
     `test-engineer` (spawned by config name from `.vibe/agents/*.toml`) for judgment work that
     must return a report.
  3. Single coherent changes, small edits, questions, reviews of small diffs → stay in the
     main session, no delegation.
- **Constraints**: personas never invoke other personas (the main session fans out and merges
  reports); subagents only narrow the session's tools/permissions — reviewer/auditor profiles
  are report-only (`write_file`/`edit` disabled, shell pinned to `ask`); max 32 sessions per
  turn; attached sessions cannot start sessions (one nesting level).
- **Spawn contract**: only `explore` or the persona config names may be spawned by name, and
  every spawn message must state task + expected report with a 40-character floor (decision 1:
  a heuristic floor, not a measured threshold — passing messages are one task + one report,
  tens to a few hundred chars; a multi-part brief belongs in a spec and a session, not in a
  spawn message). Message size never decides subagent vs. session — scope and lifetime do.
- **Pushes to `master` are denied outright** (decision 2) by the `guard-git-commit-push` hook
  (any `git push` whose refspec contains `master`, including `HEAD:master`); PR plus human
  approval per the Definition of Done.
- **Hooks fail open by design**: only tool-boundary violations are denied (unknown subagent,
  missing report contract, forbidden commit/push/shell command); judgment calls stay
  documented. Enforcement mapping and pitfalls: `.vibe/references/delegation-workflow.md`;
  config consistency guarded by `test/Vibe-Config.Tests.ps1`.
- **Cross-link**: this ADR decides *who* does the work; *what knowledge* each agent loads per
  task is ADR 0010 and `.vibe/references/ai-workflow.md`. The two stay separate but cross-linked.

## Consequences

- Delegation is predictable and cheap where cheap is right; reviews return as reports before
  merge; the spawn contract blocks reflex delegations at the tool boundary.
- Config tampering (renamed persona, dangling hook command, missing reference) fails the
  Pester suite loudly instead of warning at startup.
- The workflow is exercised further in future feature cycles; this ADR is reviewed and adjusted
  if those cycles surface problems (recorded as decision 3 in the spec).

## Alternatives

- **Docs-only, no enforcement**: rejected — hooks fail open, but tool-boundary violations
  (unknown subagent type, push to `master`, `Invoke-Expression`/`iex`, `Install-Module`,
  writes into `lib/`, force push, `rm -rf` of the tree) must be deniable.
- **40-char floor as a measured size limit**: rejected (decision 1) — heuristic floor only.
- **Master pushes allowed with a warning**: rejected (decision 2) — denied outright; PR +
  human approval is the only path to `master`.
