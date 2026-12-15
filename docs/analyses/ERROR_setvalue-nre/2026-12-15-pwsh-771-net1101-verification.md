# Experiment 2026-12-15: Is FillPDF stable on pwsh 7.7.1 (.NET 11.0.1) for repeated in-process runs?

> **Executed — 2026-12-15, verdict GREEN (see `## Results` below). Plan approved by the
> human reviewer (run counts OK, deterministic probe included, file kept uncommitted until
> results).** This file is the experiment plan plus its results. Full background:
> `2026-11-27-setvalue-nre.md` (same directory); decisions: ADR 0004 (superseded) and
> ADR 0006 (`docs/adr/0006-pin-supported-runtime-to-pwsh-7-6-lts.md`).

## Context

ADR 0006 pins the supported runtime to PowerShell 7.6 LTS (.NET 10) because pwsh 7.7.0
(.NET 11.0.0, coreclr 11.0.26.53018) miscompiles the inlined `Enum.Equals(object)` in
iText 9.8.1.1's `LineRenderer.Layout`, so the third in-process run in one session fails
with the `SetValue` NullReferenceException (see the 2026-11-27 analysis). Since then,
PowerShell **7.7.1** was released (2026-12-08), bundling **.NET 11.0.1**.

## Research findings (2026-12-15, upstream)

- Root cause is dotnet/runtime **#133817**: on .NET 11.0.0 the JIT folds
  `Enum.Equals(object)` into a boxed-payload compare without null-checking the argument;
  a boxed null `Nullable<TEnum>` (what iText passes for `RENDERING_MODE`) is
  dereferenced. Regression from #122779; works on .NET 10.
- Same iText symptom reported upstream as **#137270**, **#137382**, **#137974**
  (all on runtime 11.0.26.53018 = pwsh 7.7.0, matching our local analysis).
- Fix in main: **#133826** (milestone 12.0). Backport to `release/11.0`: **PR #137392**,
  servicing-approved, merged 2026-11-13; AndyAyersMS: "I believe this will be in
  11.0.1" (comment on #137382).
- **.NET 11.0.1** shipped in the 2026-12-08 servicing wave; coverage of that wave explicitly
  names a ".NET 11 JIT codegen bug involving nullable enums" as addressed.
- **PowerShell 7.7.1** (2026-12-08) is built on .NET SDK 11.0.101 / runtime **11.0.1**.
  This machine runs exactly that: `pwsh 7.7.1`, `.NET 11.0.1`, coreclr
  `11.0.126.57004` (vs. the broken `11.0.26.53018` of 7.7.0). pwsh 7.6 is not installed
  here, so no 7.6 control run is possible locally.

## Question and hypothesis

**Question:** is FillPDF now runnable more than 3 times in the same pwsh 7.7.1
process/context (the original failure flipped at run 3, and the third `Invoke-Pester`
in one 7.7.0 session failed per ADR 0006)?

**Hypothesis:** .NET 11.0.1 contains the #137392 null-box guard, so repeated in-process
iText layout/`SetValue` work in one pwsh 7.7.1 process never flips. The original bug was
nondeterministic, so this must be proven empirically, not inferred from release notes.

## Environment

- pwsh 7.7.1 (Microsoft Store, `Microsoft.PowerShell_7.7.1.0_x64`), .NET 11.0.1 — the
  only pwsh installed on this machine, exactly the target runtime.
- Every run logs `$PSVersionTable.PSVersion`,
  `[RuntimeInformation]::FrameworkDescription` and the coreclr file version/commit.
- All outputs go to `$env:TEMP\fillpdf-771-experiment\` (one subdir per run). Nothing is
  written to `out/`; no repo source file is modified during the experiment; probe
  scripts get a `2026-12-15-` prefix in `fillpdf-probe/`.

## Plan

1. **Step 0 — paper check.** Confirm PR #137392 is listed in the official .NET 11.0.1
   release notes (one page fetch; closes the last documentary gap).
2. **Step 1 — deterministic trigger probes (fresh processes).** The flip check from
   the 2026-11-27 analysis (plain `Paragraph` on a `Canvas`) plus one small fill, 20x
   per process, under each of: default settings, `DOTNET_TieredCompilation=0`
   (failed on the *first* layout call on 11.0.0 — the sharpest yes/no),
   `DOTNET_TieredPGO=0`. Diagnostic only; no JIT knob is proposed as a workaround.
3. **Step 2 — repeated in-process fill runs (the actual question).** In **one** pwsh
   7.7.1 process: 10 consecutive in-process invocations (`& ./FillPdf.ps1 ...`) of the
   CSV workload (`test/pdf-templates/test.pdf` + `test/test-data/data.csv` +
   `test/test-mapping/mapping.json`), each to its own temp output dir; after each run,
   read the field values back and compare with the CSV, and run the flip check. Then
   3 runs of the heavy XLSX workload (`test_Notenzeugnis.pdf` +
   `test_Notenzeugnis.xlsx`, 25 rows; needs ImportExcel, installed). 10 runs = >3x the
   observed flip point.
4. **Step 3 — repeated Pester in one process.** In one pwsh 7.7.1 process:
   `Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test` three
   times consecutively (deliberately violating the fresh-process convention — this is
   the runtime test; the 3rd run failed under 7.7.0).
5. **Step 4 — repetition against nondeterminism.** Repeat steps 2–3 in 3 fresh pwsh
   7.7.1 processes in total.
6. **Step 5 — verdict + evidence.** Record versions, run counts and any NRE with stack in
   the `## Results` section of this file.

## Success / failure criteria

- **Success:** zero `SetValue`/layout NREs across all probes; all 10 fill runs produce
  PDFs whose fields read back equal to the source data; 3x3 green Pester passes; in
  all 3 fresh processes.
- **Failure:** any single NRE → the ADR 0006 pin stays; evidence recorded here and we
  wait for a later 11.0.x.

## If green — follow-up (separate change, only after human review)

Update ADR 0006 (or add a new ADR recording pwsh 7.7.1 / .NET 11.0.1+ as supported,
keeping 7.6 LTS valid), the supported-runtime sections in `AGENTS.md`, `README.md` and
the `docs/de/` variants, and the Resolution note in `2026-11-27-setvalue-nre.md`;
optionally add the runtime hardening check ADR 0006 flags (reject .NET 11.0.0 exactly).
Per the BACKLOG trail rule, that follow-up gets its own spec + `docs/plans/<slug>/`
entry. No code behavior changes in the experiment itself.

## Decisions requested from the human reviewer

1. Run counts OK (10 in-process fill runs, 3 XLSX runs, 3 Pester passes, 3 fresh
   processes)?
2. Include the `DOTNET_TieredCompilation=0` deterministic probe (step 1)?
3. Commit this plan file now (status "Planned"), or keep it uncommitted until results?

**Answers given by human reviewer**

1. Run counts are ok
2. Include the deterministic probe
3. Don't commit the plan file now, keep it uncommited until results.

## Results (executed 2026-12-15 — verdict: GREEN, hypothesis confirmed)

**Environment (every run logged it):** pwsh **7.7.1**, `.NET 11.0.1`, coreclr
**11.0.126.57004** `@Commit: d203efbcc95e6e682202de9bfe890a1bfd20a3f9` (vs. the broken
`11.0.26.53018` of pwsh 7.7.0). ImportExcel 7.8.10, Pester 5.7.1. pwsh 7.6 is not
installed here, so no 7.6 control run was possible locally (as the plan already noted).

**Step 0 — paper check (2026-12-15, upstream):**

- dotnet/runtime **PR #137392** ("[release/11.0] Fix Enum.Equals folding for nullable
  boxed arguments", backport of #133826) is merged into `release/11.0`, closed
  2026-11-13, labels `Servicing-approved` + `area-CodeGen-coreclr`; its body references
  the iText reports #137270 / #137382. dotnet/runtime **#137382** (the iText layout NRE
  on 11.0.0) is closed as **completed** (2026-11-16).
- The official `dotnet/core` release notes for 11.0.1
  (`release-notes/11.0/11.0.1/11.0.1.md`, the only file in that folder) list **only CVEs**
  under "Notable Changes" — non-security fixes are not itemized there. So the
  documentary link is: servicing-approved backport merged into `release/11.0` after
  11.0.0 branched → ships in 11.0.1; plus third-party coverage of the 2026-12-08 wave
  naming the ".NET 11 JIT codegen bug involving nullable enums". The empirical proof is
  below — per the plan, the bug being nondeterministic had to be proven empirically
  anyway.

**Step 1 — deterministic trigger probes (3 fresh pwsh processes, 20 iterations each of
one small in-process CSV fill + plain-Paragraph flip check):**

| Configuration | Result |
| --- | --- |
| default | 20/20 iterations `flip=HEALTHY`, 0 NRE lines, baseline HEALTHY |
| `DOTNET_TieredCompilation=0` | 20/20 HEALTHY, 0 NRE lines — on 11.0.0 this failed at the **first** layout call |
| `DOTNET_TieredPGO=0` | 20/20 HEALTHY, 0 NRE lines |

**Steps 2+3+4 — one pwsh 7.7.1 process each, 3 fresh processes (`proc1`/`proc2`/`proc3`),
identical results in all three:**

- Step 2a: **10/10** consecutive in-process `& ./FillPdf.ps1` CSV runs per process
  (`rc=0`, `nre_lines=0`), each output's 5 fields read back **equal to data.csv**
  (`readback=OK`), flip check HEALTHY after every run → 30/30 across the 3 processes.
- Step 2b: XLSX fixture runs **3/3** per process, `rc=0`, flip HEALTHY. Note: the repo
  fixture `test/test-data/test_Notenzeugnis.xlsx` has **1** data row (the plan's "25 rows"
  referred to the user's original file), so a 25-row copy was additionally built under
  `$env:TEMP` (never in the repo) and run **3/3** per process with 25 PDFs each
  (`heavyOk=3/3`) → 225 heavy rows per process, 675 total.
- Step 3: **3 consecutive `Invoke-Pester -Path ./test` passes in the same process**,
  each **191 passed / 0 failed** (Pester 5.7.1), flip check HEALTHY after each pass →
  9/9 green across the 3 fresh processes. Under pwsh 7.7.0 the 3rd pass in one session
  failed (ADR 0006); on 7.7.1 it does not.
- **Zero `SetValue`/layout NREs across all probes** (every `nre_lines=0`, every
  `flip=HEALTHY`).

**Verdict against the success criteria:** all met — zero NREs across all probes; all 10
fill runs per process produce PDFs whose fields read back equal to the source data; 3×3
green Pester passes; in all 3 fresh processes. **Success → the hypothesis holds: .NET
11.0.1 contains the #137392 null-box guard and pwsh 7.7.1 does not flip.** Per the
failure criterion, ADR 0006's pin is *not* contradicted — the "if green" follow-up
(ADR 0006 update or a new ADR recording pwsh 7.7.1 / .NET 11.0.1+ as supported while
keeping 7.6 LTS valid, the runtime sections in `AGENTS.md`/`README.md`/`docs/de/`, the
Resolution note in `2026-11-27-setvalue-nre.md`, optional exact-11.0.0 rejection) is a
**separate change pending human review** and was deliberately not done here.

**Evidence:**

- Logs: `$env:TEMP\fillpdf-771-experiment\logs\2026-12-15-step1-{default,tc0,pgo0}.log`
  and `2026-12-15-step23-{proc1,proc2,proc3}.log`; all fill/flip-check outputs under
  `$env:TEMP\fillpdf-771-experiment\step1\` / `step2\`. Nothing was written to `out/`
  (verified: no file in `out/` has today's date) and no repo source file was modified —
  `git status` shows only this plan file and the two new probe scripts as untracked.
- Probe scripts (kept per the plan's `2026-12-15-` prefix rule):
  `fillpdf-probe/2026-12-15-step1-trigger-probe.ps1`,
  `fillpdf-probe/2026-12-15-step23-inprocess.ps1`.
- Probe-script gotchas found while running: `FillPdf.ps1` only calls `exit` on failure,
  so `$LASTEXITCODE` is empty after a successful in-process run (normalized to 0 in
  the probe); Pester 5.7.1's `Invoke-Pester` overwrites `$P` in the caller scope (the
  Pester loop variable is therefore not named `$p`); the 25-row temp workbook must be
  exported **without** `-NoHeader` or the first data row comes back as duplicate headers.

**Follow-up (implemented 2026-12-16 on `feature/pwsh-771-supported-runtime`, commit
`5ebaefe`; merge to `master` pending human approval):** ADR 0012
(`docs/adr/0012-support-pwsh-771-net1101-plus.md`, ADR 0006 superseded in part), spec
`docs/specs/pwsh-771-supported-runtime.md`, plan
`docs/plans/pwsh-771-supported-runtime/plan.md`, startup guard
`functions/Test-SupportedRuntime.ps1` + tests, supported-runtime sections in `AGENTS.md`,
`README.md`, `READMEs/README.de.md`, `docs/testing.md`, `docs/de/testing.md`, the
Resolution note in `2026-11-27-setvalue-nre.md`, BACKLOG entries (EN/DE) and the curated
graph (`docs/graphs/fillpdf-pipeline/`).
 