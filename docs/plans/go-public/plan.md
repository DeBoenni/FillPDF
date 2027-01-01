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
- [x] **Task 3: Branch rulesets protecting the default branch** — human-owned (GitHub
  side, not repo content): PR required, status checks (CI from Task 4) green, no
  force pushes on `master`.
  - Done 2027-01-01 (human, GitHub side): rulesets in place for `master` and `dev`.
    Caveat recorded by the human: GitHub rulesets only enforce on public
    repositories — they activate with the visibility flip to public.
- [x] **Task 4: CI test workflow** — `.github/workflows/test.yml`: on push/PR to
  `dev` and `master`, run the smoke harness
  `pwsh -File test/test_FillPDF.ps1` and the unit suite in a fresh process
  (`Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test`) on a
  pwsh 7.6 LTS or 7.7.1+ runner (ADR 0012 runtime rule).
  - Done 2027-01-01, commit `1e7799d`. Matrix ubuntu-latest + windows-latest
    (runner images preinstall pwsh 7.6 LTS, actions/runner-images#14150) with an
    explicit ADR 0012 guard step that fails loudly on an unsupported runtime;
    Pester 5.7.1 and ImportExcel 7.8.10 pinned to the locally verified versions
    (install happens in CI only — ADR 0003 keeps the tool itself install-free);
    smoke harness and Pester suite each in a fresh pwsh process; least-privilege
    `permissions: contents: read`. YAML validated with js-yaml; guard logic
    exercised locally on pwsh 7.7.1. The workflow runs only once the branch is
    pushed and a PR into `dev` exists (human-side).
- [x] **Task 5: Release zip workflow** — `.github/workflows/release.yml`: on tag
  `v*`, build a minimal zip (`FillPdf.ps1`, `functions/`, `lib/`, `README.md`,
  `READMEs/`, license files; exclude `test/`, `docs/`, `out/`, `.vibe/`, `.github/`)
  and attach it as an asset to the GitHub Release.
  - Done 2027-01-01, commit `2154b6a`. Stages the listed paths into a
    `FillPDF-<tag>/` top-level folder, zips, and attaches via the preinstalled
    `gh` CLI (no third-party release action; `permissions: contents: write`).
    Deviation from the literal plan text, flagged for human veto: `*.nupkg*`
    provenance files inside `lib/` are excluded from the zip (the unpacked runtime
    assets they contain are already present; the originals remain in the repo) —
    all license/NOTICE files stay in. Staging verified locally: 124 zip entries,
    ~3.4 MB. Producing the zip on a test tag before the real `v1.0.0` is
    human-side (requires pushing a tag).
  - Refined 2027-01-01 per human decision ("minimal + CHANGELOG"): `CHANGELOG.md`
    joins the staged top-level files, and the zip exclusion inside `lib/` grows to
    `*.nupkg*` + `*.xml` (IntelliSense docs, 7.5M — never loaded at runtime,
    Import-iText loads DLLs only) + `*.p7s`/`*.nuspec` (232K package metadata).
    Repo content untouched. New zip content: 5 top-level files + `functions/`
    (12) + `lib/` 56 files / 6.3M (22 DLLs, all license/NOTICE files, 3 md) —
    ~6.5M uncompressed total (was 14.2M), est. ~1.6M zipped. Verified: YAML
    re-validated with js-yaml; the find expression tested on a scratch directory
    (deletes exactly the intended patterns incl. nested, keeps .dll/.txt).
- [x] **Task 6: Compose the repo description** — GitHub "About" short description +
  topics for the repository page.
  - Drafted 2027-01-01 (applying it in the GitHub About settings is human-side):
    - Description: "Fill PDF AcroForm fields from CSV or Excel data — PowerShell 7
      tool with vendored iText, one filled PDF per data row"
    - Topics: `powershell` `pdf` `acroform` `itext` `csv` `xlsx` `excel`
      `pdf-forms` `document-automation`
- [x] **Task 7: Project-level `LICENSE`** — AGPL v3 at repo root, matching the vendored
  iText license (`lib/itext.9.8.1.1/LICENSE.md`, `gnu-agpl-v3.0.md`); README already
  carries the AGPL compliance note.
  - Done 2027-01-01, commit `04ac785`: root `LICENSE` is the canonical AGPL v3
    plain text (gnu.org/licenses/agpl-3.0.txt, fetched 2027-01-01; all 18 sections
    + END OF TERMS AND CONDITIONS verified against the vendored markdown copy),
    CRLF per repo convention.
- [x] **Task 8: v1 scope decisions** — resolve the P2 missing-`-Data` error message
  (format-neutral, smoke-tested), decide the held ADR 0009 merge
  (`docs/plans/output-file-name-template/plan.md`), refresh the human-only
  `docs/ai-workflow/` pages for vibe-stack 1.0.0, add the missing
  `.vibe/references/ai-workflow.md` (spec `ai-knowledge-layers-and-graphs.md`, E4).
  - Done 2027-01-01:
    - P2 missing-`-Data` message: resolved — the message was already format-neutral
      since `574a79d` (names CSV and XLSX equally); the missing smoke-test check
      was added (exit 1, stderr names `missing -Data`, no regression to the old
      CSV-only wording) and is green — commit `012affb`; BACKLOG P2 moved to
      Completed (EN + DE).
    - Held ADR 0009 merge: already resolved before this session — merged to
      `master` via PR #3 on 2026-12-14 (`7e41d97`) after human approval; the stale
      "merge held" BACKLOG lines were corrected (EN + DE).
    - `.vibe/references/ai-workflow.md`: already exists and implements spec E4
      (six-step load order + `graphify-out/` policy); the stale spec status row
      was updated to "Done 2027-01-01".
    - `docs/ai-workflow/` pages refresh: done on explicit human request — the human
      clarified the pages are AI-editable on request but stay out of the AI
      knowledge load order; the AGENTS.md knowledge-map wording was corrected
      accordingly. All three variants (Mermaid, native HTML, i18n EN/DE) updated
      to vibe-stack 1.0.0: 7 bash hooks, 6 personas, 71 skills,
      `test/vibe-config.tests.sh` (49 tests), spawn contract enforced natively;
      BACKLOG P3 moved to Completed (EN + DE).
- [x] **Task 9: CHANGELOG + first tag** — add `CHANGELOG.md` (Keep a Changelog style),
  tag `v1.0.0` on `master` after merging `dev`; the tag triggers Task 5.
  - Done 2027-01-01: CHANGELOG renamed to `[1.0.0] - 2027-01-01` (commit `123d1f6`),
    `dev` merged into `master` via PR #7 (merge commit `87d307c`), annotated tag
    `v1.0.0` created at `87d307c` and pushed; the Release workflow published
    [FillPDF v1.0.0](https://github.com/DeBoenni/FillPDF/releases/tag/v1.0.0)
    (2027-01-01T16:50:30Z, github-actions[bot]). Earlier dry run: tag `v0.0.0-test`
    produced a release whose zip was extracted and verified running standalone
    (default CSV run exit 0; `-NoFlatten` custom `_fileName` run writes
    `Mustermann_Max-001.pdf`/`Musterfrau_Erika-002.pdf`; field values read back via
    the zip's own lib). Scratch tag deleted; `actions/checkout` bumped to v5
    (Node 24) in both workflows after the dry run's deprecation annotation
    (commit `dcfb471`).
- [x] **Task 10: Keep ImportExcel external (ADR 0016)** — decision from go-public
  planning 2027-01-01: do not vendor ImportExcel/EPPlus into `lib/`; the bundled
  EPPlus.dll is Polyform Noncommercial 1.0.0 (commercial use requires a paid EPPlus
  license; EPPlus 5+ also requires a license context set in code). Recorded in
  `docs/adr/0016-keep-importexcel-external.md`; README already documents
  `Install-Module ImportExcel` as the XLSX-only prerequisite. Curated graph updated:
  new `plan_gopublic` node (the go-public plan was the only plan under `docs/plans/`
  missing from the graph) with implements-edges to ADR 0015/0016; adr_0016 keeps
  `refines adr_0003`, drops the redundant `affects read_excel` edge, and moves to
  the Decisions & analyses community.
  - Done 2027-01-01.

## Verification

- `bash test/vibe-config.tests.sh` green (AGENTS.md knowledge-map paths resolve).
- `pwsh -NoProfile -File tools/Check-GraphDrift.ps1` green.
- `pwsh -File test/test_FillPDF.ps1` and the pinned Pester suite green on the branch.
- GitHub Actions: test workflow green on the `feature/go-public` PR into `dev`;
  release workflow produces the zip on a test tag before the real `v1.0.0`.
  - Done 2027-01-01: test workflow green on PR #6 (both runners, after the
    platform-stable fix `e3ab2a0`); re-triggered on the `dev` pushes `123d1f6`
    and `dcfb471`. Release workflow proven on the `v0.0.0-test` dry run and on
    the real `v1.0.0` tag (release published 2027-01-01T16:50:30Z). The dry-run
    zip was extracted and verified running standalone (see Task 9).

Results 2027-01-01 (pwsh 7.7.1, local): vibe-config suite 49 passed / 0 failed;
graph drift OK (33 hashed sources match); smoke harness "All checks passed."
(incl. the new missing-`-Data` checks); Pester 5.7.1 fresh process 154 passed /
0 failed / 0 skipped. Release zip content verified end-to-end: 56 lib files
(22 dll, 31 license/NOTICE, 3 md), zero `*.nupkg*`/`*.xml`/`*.p7s`/`*.nuspec`,
~6.5 MB uncompressed.
