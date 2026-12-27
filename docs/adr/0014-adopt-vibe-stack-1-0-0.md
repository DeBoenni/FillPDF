# ADR 0014: Adopt vibe-stack 1.0.0 as the AI assistant system foundation

## Status

Accepted — 2026-12-27

## Context

The project's AI assistant system (`.vibe/`, shaped by ADR 0010 and ADR 0011) was a
hand-maintained pack: 20 process skills, three personas (`code-reviewer`, `security-auditor`,
`test-engineer`), six PowerShell hook scripts, and a Pester-based config guard
(`test/Vibe-Config.Tests.ps1`). On 2026-12-27 the generic stack files were refreshed from
vibe-stack 1.0.0. `.vibe/manifest.json` records the installed inventory with sha256 hashes and
two classes: `generic` files come byte-identical from the stack and are the only ones
`vibe-stack-update` may overwrite; `template` files were rendered per project and stay
project-owned.

Verification on 2026-12-27 showed two operational facts worth recording: project-local hooks
load only when the folder is trusted **and** at session start — a session that began before the
refresh ran with no hooks active (the guard let a force-push probe through), while after a CLI
restart the identical probe was denied; and every hook fails open (exit 0) on error, with a
missing `jq` disabling the JSON-based rules behind one warning.

## Decision

Adopt vibe-stack 1.0.0 as the foundation of `.vibe/`:

- **Skills**: 71 generic process skills (was 20), meta-skill `using-vibe-stack-skills`,
  `vibe-mode` orchestrator with playbooks. The upstream pack's web/CI-only skills
  (frontend-ui-engineering, api-and-interface-design, browser-testing-with-devtools,
  performance-optimization, ci-cd-and-automation) are deliberately not installed.
- **Personas**: six `.md` + `.toml` pairs, all `agent_type = "subagent"` with `instructions`
  pointing at the `.md` (single source of truth): project-specific `code-reviewer`,
  `security-auditor`, `test-engineer`; stack-rendered `delegate-worker`, `comment-hunter`,
  `interrogator`. Report-only profiles disable `write_file`/`edit` and pin shell tools to
  `permission = "ask"`.
- **Hooks**: bash scripts (`.vibe/hooks/*.sh` plus shared `lib.sh`; `jq` required; fresh bash
  per event; fail-open) replace the PowerShell helpers. Seven hooks: `session-context`
  (`session_start`), `run-tests-after-test-engineer` (`post_agent`), `run-fast-checks`
  (`post_agent`, match `main`; fast-check command = `pwsh -NoProfile -File
  tools/Check-GraphDrift.ps1`), `guard-shell` (`pre_tool`), `guard-shell-audit` (`post_tool`,
  log-only), `guard-file-write` (`pre_tool`, protects `lib/` by path identity),
  `guard-git-commit-push` (`pre_tool`). Removed with the refresh: `pester-after-test-engineer`
  (renamed to `run-tests-after-test-engineer`), `review-verdict-notice`, and
  `validate-subagent-spawn` (spawning personas by config name remains the convention).
- **Config guard**: moved from the Pester test `test/Vibe-Config.Tests.ps1` (deleted) to the
  bash suite `test/vibe-config.tests.sh` (49 tests), run via `bash test/vibe-config.tests.sh`.
- **Project-owned templates stay project-owned**: `AGENTS.md`, the three project persona pairs,
  `.vibe/hooks.toml`, and the project sections of `.vibe/references/*`.

## Consequences

- Positive: one manifest inventory for the whole setup; a documented update path
  (`vibe-stack-update` refreshes `generic` files only); hook enforcement verified active
  (guard probe denied after restart); config guard suite green (49/49).
- ADR 0010 and ADR 0011 remain valid for their decisions; their present-tense enforcement
  descriptions (old hook names, `test/Vibe-Config.Tests.ps1`) are superseded by this ADR. The
  historical decision records themselves stand unchanged, as do the point-in-time references in
  `docs/plans/*` and the specs' decision logs.
- Living docs updated on 2026-12-27: `AGENTS.md`, `docs/BACKLOG.md` (+ `docs/de/BACKLOG.md`),
  the enforcement mapping in `docs/specs/delegation-workflow.md`, and the curated graph
  (`docs/graphs/fillpdf-pipeline/`, ADR 0011 node description).
- Housekeeping the same day: three `.vibe/references/` checklists (accessibility, performance,
  observability) that were deliberately deleted earlier (AGENTS.md "Removed on purpose") were
  removed from `.vibe/manifest.json`, which still listed them.
- Open follow-ups tracked in `docs/BACKLOG.md`: recreate the human-only `docs/ai-workflow/`
  visualizations (they still depict the pre-1.0.0 hooks); `CONSTRAINTS.md` floor-guard wiring
  is not yet opted in.

## Verification (reproduce)

- `bash test/vibe-config.tests.sh` → 49 passed, 0 failed, exit 0 (2026-12-27).
- `pwsh -NoProfile -File tools/Check-GraphDrift.ps1` → exit 0, 30 hashed sources match.
- `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"`
  → 154 passed, 0 failed (Pester 5.7.1, fresh process).
- Hook guard probe: `echo git push --force origin master` was denied with
  "force push is not allowed in this project" after a CLI restart (before the restart the same
  session ran with no hooks loaded).
