# Session handoff template — restartable session boundaries

Implements the `context-engineering` skill's "Restartable Session Boundaries" contract for
this repo (spec E6, decision 2026-12-14: **scratchpad only** — never committed, no
`docs/sessions/`, no PII, no row data). At a task boundary, copy this template into the
session scratchpad (e.g. `handoff-<date>-<slug>.md`) and fill it in. The next session reads
it as the top of layer 5 before acting, then re-runs `git status` and the verification
commands below — the artifacts and the repo state are the source of truth, not the note.

```markdown
# Handoff — <task slug> — <date>

## Scope and decisions (accepted)
- Scope: <what this task was, in one or two sentences>
- Decisions: <spec/plan/ADR references with the locked answers, e.g.
  docs/specs/ai-knowledge-layers-and-graphs.md decisions 1-6; ADR 0010>
- Human gates: <what is approved, what still needs human approval — never infer
  approval from a previous conversation>

## Task status
- Plan: <docs/plans/<slug>/plan.md> — last completed phase: <...>; next pending: <...>
- Checkboxes in the plan file are the only progress record.

## Files changed and working-tree state
- `git status` output at handoff: <branch, modified/untracked files>
- Committed? <yes: commit hashes / no: changes are uncommitted, do not lose them>

## Verification — exact commands and outcomes
- <command 1> → <outcome, e.g. "Pester 5.7.1 fresh pwsh: 41 passed / 0 failed">
- <command 2> → <outcome>
- Re-run these in the next session when the recorded baseline is missing or the
  code has moved.

## Open questions, risks, required approvals
- <unresolved questions for the human>
- <risks / known failure modes — point at docs/analyses/ERROR_*/ where relevant>
- <approvals still required before merge/push>
```
