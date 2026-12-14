# Delegation and Sessions — when to use which mechanism

FillPDF work is delegated through two different mechanisms. They differ in lifetime,
isolation and cost — match the mechanism to the work, don't use the heavier one by default.

| | Child agent / TOML subagent (spawned in the current session) | `start_session` (separate session) |
|---|---|---|
| Lifetime | Dies with the current session; the result returns as a message | Lives on its own; survives this session (detached) or reports back and archives with it (attached) |
| Isolation | Shares this session's checkout and context | `new_worktree` = own branch + own files; `current_checkout` = sees uncommitted changes here |
| Best for | Parallel subtasks, codebase searches, independent review/verification, self-contained tasks that would flood this context | Independent parts that each need their own branch, PR or test run |
| Cost | Cheap; a child can be reused and keeps its context | Full session: own model, approval policy, todo list |

## Decision rule

1. **Needs its own branch/PR, or must outlive this session?** → `start_session`
   (`placement = "new_worktree"`, `link = "attached"` for a part of this session's task;
   `detached` when it should outlive it). In this repo that means feature work off `master`
   (e.g. `feature/output-file-name-template`, which has a human hold on merge): one
   attached session per part, coordinated from the main session.
2. **A subtask, search or review within the current change?** → child agent in this session:
   - `explore` (built-in, read-only: shell grep + file reads + skills) for searches where only
     the answer is needed — "find all callers of `ConvertTo-FieldMap`", "which ADRs constrain
     `Set-PdfFormFields`". Keep only the answer in the main context.
   - The persona subagents (`code-reviewer`, `security-auditor`, `test-engineer`, spawned by
     config name from `.vibe/agents/*.toml`) for judgment work that must return a report.
     Personas never invoke other personas — the main session fans out and merges reports.
3. **Single coherent change, small edits, questions, reviews?** → stay in the main session,
   no delegation at all.

## Pitfalls

- Never use a subagent for work that must outlive the session — its context dies with it.
- Don't spawn a session for a two-line fix.
- At most 32 sessions per turn; attached sessions cannot start sessions themselves
  (keep nesting one level deep).
- Child agent names are permanent but reusable with their context intact.
- Subagents run on the session's model and can only narrow the session's tools/permissions
  (the persona profiles exploit this: reviewer/auditor have `write_file`/`edit` disabled).

## Enforcement (`.vibe/hooks.toml`, tested by `test/Vibe-Config.Tests.ps1`)

- `validate-subagent-spawn` (`pre_tool` on `agents_spawn`): only `explore` or the persona
  config names may be spawned by name, and every spawn message must state task + expected
  report (min. 40 chars — a one-sentence floor, not a size limit: passing messages are one
  task + one report, tens to a few hundred chars; a multi-part brief belongs in a spec
  and a session, not in a spawn message). Small edits stay in the main session.
- `guard-git-commit-push` (`pre_tool` on shell tools): no commits staging `out/`, `*.nupkg`,
  logs or real PDFs/data files outside `test/`; no push targeting `master` (PR + human
  approval per the Definition of Done).
- `guard-shell`: no force push, no writes into `lib/`, no `Invoke-Expression`/`iex`,
  no `Install-Module`, no `rm -rf` of the tree — applies to subagent calls too.
- `pester-after-test-engineer` runs the Pester suite after each `test-engineer` turn;
  `review-verdict-notice` surfaces REQUEST CHANGES / CRITICAL verdicts; `session-context`
  injects branch + git status at session start.

Hooks fail open by design: a broken hook warns but never blocks a turn. What can be denied
at the tool boundary (unknown subagent, missing report contract, forbidden commit/push) is
enforced; what is merely inadvisable ("small fix") stays a documented judgment call.

## What knowledge the spawned agent loads

This file decides *who* does the work. *What knowledge* that agent loads per task — AGENTS.md
+ `git status`, the curated graph query, the ADRs/specs/plans the graph edges point to,
source + tests, `docs/analyses/` first on failure — is defined in
[`ai-workflow.md`](ai-workflow.md). Every spawned child follows that load order; the
persona preambles in `.vibe/agents/*.md` ("Load first" sections) name the concrete files
for their role.
