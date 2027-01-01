# Implementation Plan: go public with a working v1

Branch: `feature/go-public` (off `dev`). Branching model per ADR 0015
(`docs/adr/0015-branching-model-master-dev-feature.md`): `master` = release line,
`dev` = development, feature branches off `dev`. Checkbox progress record.

## Context

FillPDF is a working PowerShell 7 tool (smoke harness + Pester 5.7.1 suite green on
pwsh 7.6 LTS / 7.7.1+, ADR 0012). Goal: first public v1 on GitHub with CI and a
downloadable release zip. Open pre-v1 items found in `docs/BACKLOG.md`: no P0/P1
blockers; one P2 code item (format-neutral missing `-Data` error message), plus docs
and packaging work. No `.github/` directory, no CHANGELOG, no project-level `LICENSE`
file exist yet.

## Tasks

- [x] **Task 1: Record the branching model** — ADR 0015 + `AGENTS.md` Git section
  updated; committed on `dev` as `724849b`. Curated graph intentionally unchanged
  (process decision, not a pipeline node; drift check stays green).
- [x] **Task 2: Create `dev`** from `master` as the development branch.
- [ ] **Task 3: Branch rulesets protecting the default branch** — human-owned (GitHub
  side, not repo content): PR required, status checks (CI from Task 4) green, no
  force pushes on `master`.
- [ ] **Task 4: CI test workflow** — `.github/workflows/test.yml`: on push/PR to
  `dev` and `master`, run the smoke harness
  `pwsh -File test/test_FillPDF.ps1` and the unit suite in a fresh process
  (`Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test`) on a
  pwsh 7.6 LTS or 7.7.1+ runner (ADR 0012 runtime rule).
- [ ] **Task 5: Release zip workflow** — `.github/workflows/release.yml`: on tag
  `v*`, build a minimal zip (`FillPdf.ps1`, `functions/`, `lib/`, `README.md`,
  `READMEs/`, license files; exclude `test/`, `docs/`, `out/`, `.vibe/`, `.github/`)
  and attach it as an asset to the GitHub Release.
- [ ] **Task 6: Compose the repo description** — GitHub "About" short description +
  topics for the repository page.
- [ ] **Task 7: Project-level `LICENSE`** — AGPL v3 at repo root, matching the vendored
  iText license (`lib/itext.9.8.1.1/LICENSE.md`, `gnu-agpl-v3.0.md`); README already
  carries the AGPL compliance note.
- [ ] **Task 8: v1 scope decisions** — resolve the P2 missing-`-Data` error message
  (format-neutral, smoke-tested), decide the held ADR 0009 merge
  (`docs/plans/output-file-name-template/plan.md`), refresh the human-only
  `docs/ai-workflow/` pages for vibe-stack 1.0.0, add the missing
  `.vibe/references/ai-workflow.md` (spec `ai-knowledge-layers-and-graphs.md`, E4).
- [ ] **Task 9: CHANGELOG + first tag** — add `CHANGELOG.md` (Keep a Changelog style),
  tag `v1.0.0` on `master` after merging `dev`; the tag triggers Task 5.

## Verification

- `bash test/vibe-config.tests.sh` green (AGENTS.md knowledge-map paths resolve).
- `pwsh -NoProfile -File tools/Check-GraphDrift.ps1` green.
- `pwsh -File test/test_FillPDF.ps1` and the pinned Pester suite green on the branch.
- GitHub Actions: test workflow green on the `feature/go-public` PR into `dev`;
  release workflow produces the zip on a test tag before the real `v1.0.0`.
