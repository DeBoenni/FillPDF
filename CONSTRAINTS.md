# Constraints

Last reviewed: 2026-12-27 during the vibe-stack 1.0.0 adoption (see `docs/adr/0014-adopt-vibe-stack-1-0-0.md`)

The measurable quality floor for this project, maintained with the `constraint-driven-development`
skill. Relationship to the Definition of Done (`.vibe/references/definition-of-done.md`): the
DoD is the per-change bar every change clears ("is this finished to our standard?"); this file is
the standing floor ("what is good enough to ship, with numbers and the commands that enforce
them"). The DoD points here; this file does not replace the DoD.

Do not weaken this file to make a change pass. Route exceptions through the Exceptions table with
an owner and an expiry.


## Floor (standing bar; automation status see below)

- No new suppression comments: `@ts-ignore`, `eslint-disable`, `# noqa`, `# type: ignore`
- No unimplemented stubs: `throw new Error("Not implemented")`, empty `catch {}`
- No skipped or deleted tests without a reason in the commit message
- No secrets in source
- This file does not get weakened to make a change pass

Automation status 2026-12-27: a floor guard script exists at
`.vibe/skills/constraint-driven-development/references/floor-guard.md` but is **not wired into
the `run-fast-checks` hook** — the project has not opted in (no `.vibe/hooks/floor-guard.mjs`;
the guard suite skips the floor-guard pins for that reason). The `run-fast-checks` fast-check
command currently runs `pwsh -NoProfile -File tools/Check-GraphDrift.ps1` once per main-agent
turn (`post_agent` match `main`). Until the floor guard is wired in, this floor is enforced by
review against this file and the Definition of Done, not by an automated diff-scoped check
against `master`. When it is wired in, the fast-check command must complete in seconds — never
the full test suite; a hard failure returns as a deny (injected as a retry message so the agent
fixes its own output), infrastructure problems warn only.

## Enforced with numbers

| Dimension | Rule | Checked by | Runs at |
|-----------|------|-----------|---------|
| <!-- e.g. Types: zero type errors --> | | | |

Every row names the command that produces the verdict — a dimension with a number and no command
is an aspiration, not a constraint.

## Measured, not yet enforced

| Metric | Today | Direction |
|--------|-------|-----------|
| <!-- e.g. project test coverage --> | | must not fall |

## Exceptions

| ID | Rule | Path | Reason | Owner | Expires |
|----|------|------|--------|-------|---------|
| W1 | | | | | |
