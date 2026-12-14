# AI workflow — per-task load order in this repo

What knowledge to load, and in which order, for any FillPDF task. This file answers *what
knowledge each agent loads*; `delegation-workflow.md` (same directory) answers *who does the
work* — child agent / TOML subagent vs. separate session. Keep the two cross-linked, do not
merge them. Step 1 below is automated by the `session-context` hook (`.vibe/hooks.toml`):
branch + `git status` are injected into every new session.

## Load order

1. **Rules + working state (automatic).** `AGENTS.md` is auto-loaded at session start; the
   `session-context` hook adds the current branch and `git status`. If you resumed mid-task
   without it, run `git status` yourself first.
2. **Locate the touched area in the curated graph.** Read the community overview in
   `docs/graphs/fillpdf-pipeline/GRAPH_REPORT.md`, then query the graph itself:

   ```
   graphify query "<question about the touched files>" --graph docs/graphs/fillpdf-pipeline/graph.json
   ```

   For whole-repo questions ("who calls `ConvertTo-FieldMap`?", "what does this diff touch?")
   build the ephemeral graph once per session with the `graphify` skill (`graphify-out/`,
   gitignored) and use the `understand-*` skills on it — never commit `graphify-out/`.
3. **Read only the decision docs the graph points to.** Incoming `decides` / `affects` edges
   of the touched nodes lead to the relevant `docs/adr/`, `docs/specs/` and `docs/plans/`
   files — read those, not all of them. Reverse lookup:

   ```
   graphify affected "<node label>" --relation decides --graph docs/graphs/fillpdf-pipeline/graph.json
   ```
4. **Read the source and its tests**: `FillPdf.ps1`, `functions/*.ps1`, `test/*.Tests.ps1`
   (see `.vibe/references/testing-patterns.md` for the Pester commands).
5. **On failure, check `docs/analyses/` first**, then debug. Known incident analyses with
   probe scripts live under `docs/analyses/ERROR_*/` — e.g. the `SetValue` NRE analysis before
   touching anything in `functions/Set-PdfFormFields.ps1`.
6. **Compact per the `context-engineering` skill** before the window fills; keep task-critical
   content (the current error, the active constraint) last in context, not buried in the middle.

## The two graph lifetimes (keep them distinct)

| | Committed curated graph | Ephemeral full-repo graph |
|---|---|---|
| Path | `docs/graphs/fillpdf-pipeline/` | `graphify-out/` |
| Built | deterministic, 0 tokens, no LLM, no network | per session, may use LLM extraction |
| Committed? | yes — source of truth | no — gitignored, rebuilt per session |
| Drift | `docs/graphs/fillpdf-pipeline/sources.sha256` hashes, enforced by `test/GraphDrift.Tests.ps1` in the Pester suite; manual pre-commit check: `pwsh -NoProfile -File tools/Check-GraphDrift.ps1` | none (ephemeral) |

Rebuild the curated graph after changing any hashed source (needs the `graphifyy` Python
package; on Windows set `PYTHONUTF8=1` so the console can print the `→` labels):

```
PYTHONUTF8=1 python docs/graphs/fillpdf-pipeline/build_pipeline_graph.py
sha256sum FillPdf.ps1 functions/*.ps1 docs/adr/*.md test/test-mapping/mapping.json \
  test/test-data/data.csv test/test-data/test_Notenzeugnis.xlsx \
  test/pdf-templates/test.pdf > docs/graphs/fillpdf-pipeline/sources.sha256
```

Run the rebuild twice — `graph.json` must be byte-identical. Full mechanics:
`docs/graphs/fillpdf-pipeline/README.md`.

## Verification commands (run as written)

- Graph rebuild (deterministic): `PYTHONUTF8=1 python docs/graphs/fillpdf-pipeline/build_pipeline_graph.py`
- Graph query: `graphify query "which decisions constrain Set-PdfFormFields" --graph docs/graphs/fillpdf-pipeline/graph.json`
- Drift check: `pwsh -NoProfile -File tools/Check-GraphDrift.ps1`
- Test suite (fresh process, Pester pinned):
  `pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test"`
