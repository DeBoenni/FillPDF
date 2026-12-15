# Branching-Modell

Status: accepted — 2026-12-14 (Backlog-Eintrag „Branching-Modell definieren und dokumentieren",
`docs/BACKLOG.md`)

## Kontext

Das Repository wird öffentlich (GitHub, Visibility „public"). Das gesamte Repository —
inkl. `test/`, `.vibe/` und `AGENTS.md` — ist auf beiden Langzeit-Branches öffentlich; es gibt
keinen Datei-Split zwischen den Branches. `.vibe/` und `AGENTS.md` bleiben bewusst im Repo: Sie
dokumentieren die Konventionen und Workflows, mit denen Mitentwickler in diesem Projekt arbeiten.

## Branches

| Branch | Zweck | Sichtbarkeit |
| ------ | ----- | ------------ |
| `master` | Öffentlicher, immer grüner Release-Zweig. Code, README und `docs/` sind hier versionsgleich mit den Funktionen. | public |
| `dev` | Reiner Integrationszweig. Hier laufen Feature-Branches zusammen und werden reviewed/getestet, bevor sie nach `master` gehen. | public |
| `feature/<slug>` | Arbeit an einem Feature oder einer Änderung, jeweils von `dev` abzweigend. | public |

Es gibt keine weiteren Langzeit-Branches. Releases werden nicht über Branches, sondern über
Tags auf `master` markiert (optional, nach Bedarf).

## Workflow

1. `feature/<slug>` von `dev` abzweigen.
2. Änderung umsetzen; bei Verhaltensänderungen Test in `test/` ergänzen
   (`Invoke-Pester -Path ./test`, `pwsh -File test/test_FillPDF.ps1`).
3. PR von `feature/<slug>` nach `dev`; Review und Tests abwarten.
4. PR von `dev` nach `master` (Sammel-PR oder einzelner Feature-PR, nach Umfang).
5. Nach Merge ist `master` der veröffentlichte Stand.

Designentscheidungen, die über „einfachen Code hinausgehen“, folgen der Trail-Regel aus
`docs/BACKLOG.md`: BACKLOG → Spec (`docs/specs/`) → Plan (`docs/plans/`) → ADR (`docs/adr/`).

## Branch-Protection

- `master`: PR-Pflicht (keine direkten Pushes), Review erforderlich, Status-Checks grün
  (sobald CI eingerichtet ist, siehe Backlog), Branch kann nicht gelöscht werden.
- `dev`: PR-Pflicht empfohlen, damit der Integrationszweig reviewt bleibt.

## Public Release (einmalig)

1. Secrets-/History-Audit über alle Commits (z. B. gitleaks/trufflehog).
2. `LICENSE` (AGPL v3) und Lizenz-Hinweis im README sind committet.
3. Dieses Branching-Modell ist dokumentiert und auf `master` und `dev` übernommen.
4. Branch-Protection auf `master` einrichten.
5. In den GitHub-Einstellungen die Visibility des Repos auf „public" stellen.
