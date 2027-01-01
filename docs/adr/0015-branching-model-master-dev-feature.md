# ADR 0015: Branching model — master (release), dev (development), feature branches off dev

## Status

Accepted — 2027-01-01 (decided by the human in the go-public planning session)

## Context

The project is preparing to go public with a working v1 release. Until now the repo
practiced a light trunk-based model: `master` was the default branch, feature branches
were cut off `master`, and the human merged them via PR (`AGENTS.md` → Git;
`guard-git-commit-push` denies pushes to `master`). The vibe-stack skill
`git-workflow-and-versioning` recommends trunk-based development and warns that
long-lived development branches accumulate merge risk. The human explicitly chose the
master → dev → feature model instead, based on prior experience with it, and asked for
it to be recorded.

## Decision

Adopt a three-level branching model:

- **`master`** — the default branch and the working release line. Only release-ready,
  human-approved merges land here (PR + human approval; pushes denied by
  `guard-git-commit-push`). v1.0.0 is tagged on `master`.
- **`dev`** — the long-lived development branch, cut from `master`. All ongoing work
  integrates here; CI runs on `dev` and on its feature branches.
- **`feature/<slug>`** — short-lived branches cut from `dev`, one change per branch,
  merged back into `dev` via PR with human approval.

Releases flow `dev` → `master` (merge or PR at release time), then a tag on `master`.
Hotfixes branch from `master` and merge back into both `master` and `dev`.

## Consequences

- `AGENTS.md` → Git is updated to name `dev` as the development branch and
  `feature/*` branches as cut from `dev` (was: from `master`).
- The `guard-git-commit-push` hook still denies direct pushes to `master`; pushes to
  `dev` remain allowed for the human, agents work on feature branches.
- The deliberate deviation from the trunk-based recommendation in
  `.vibe/skills/git-workflow-and-versioning/SKILL.md` is recorded here: the skill's
  "dev branches are costs" warning is accepted as a known trade-off in exchange for a
  stable release line on `master` and batched releases.
- Cost to manage: `dev` must stay green (CI on `dev`) and be merged to `master` at
  every release, or the two lines diverge.

## Alternatives

- **Trunk-based (status quo, skill recommendation):** feature branches off `master`,
  `master` always releasable, tag releases directly. Rejected by the human for the
  public release: no batched stabilization line for v1.
- **Trunk-based + short-lived release branch:** feature branches off `master`, a
  temporary `release/v1.0.0` branch only for stabilization. Rejected for the same
  reason — the human wants a permanent `dev` line, not a one-off release branch.

## Verification (reproduce)

- `git branch` shows `master`, `dev`, and `feature/*` branches with the topology above.
- `git log --graph --oneline --all` shows feature branches merging into `dev` and
  release merges from `dev` into `master`.
- `bash test/vibe-config.tests.sh` passes with the updated `AGENTS.md` (knowledge-map
  paths still resolve).
- `pwsh -NoProfile -File tools/Check-GraphDrift.ps1` passes after the curated graph is
  rebuilt with `python docs/graphs/fillpdf-pipeline/build_pipeline_graph.py`.
