# Ideen-Backlog

<p align="center">
  <a href="../BACKLOG.md">English</a> | <a href="BACKLOG.md">Deutsch</a>
</p>

Ideen, Erweiterungen und technische Verbesserungen, die für FillPDF in Betracht gezogen werden.

## Trail-Regel: von der Idee zum ADR

Nimmt ein Eintrag die Arbeit auf, braucht er zuerst `docs/specs/<slug>.md` (Status DRAFT) und
`docs/plans/<slug>/plan.md`. Bei Annahme der Spec wird die Design-Entscheidung als ADR unter
`docs/adr/` festgehalten und — berührt sie die Pipeline — als Knoten/Kante im kuratierten
Graphen (`docs/graphs/fillpdf-pipeline/`; Drift-Prüfung über `sources.sha256`, siehe
`test/GraphDrift.Tests.ps1` und `tools/Check-GraphDrift.ps1`). So bleibt die Kette
BACKLOG → Spec → Plan → ADR → Graph nachvollziehbar.

## Prioritätslegende

| Stufe | Markierung | Bedeutung                                                     |
| ----- | ---------- | ------------------------------------------------------------- |
| P0 | 🔴 | Blocker – verhindert andere Arbeiten oder Releases |
| P1 | 🟠 | Hoch – große Auswirkung, sollte als Nächstes umgesetzt werden |
| P2 | 🟢 | Mittel – wertvoll, eingeplant |
| P3 | 🟣 | Niedrig – wünschenswert |
| P4 | ⚫ | Irgendwann – zurückgestellt, keine Zusage |

Der Aufwand kann optional an das Prioritätskennzeichen angehängt werden:

- [P1|S]
- [P2|M]
- [P3|L]
- [P4|XL]

Priorität und Aufwand sind voneinander unabhängige Dimensionen.

## Prioritätsübersicht

| Stufe | Offene Einträge |
| ----- | --------------: |
| P0 | 0 |
| P1 | 0 |
| P2 | 1 |
| P3 | 4 |
| P4 | 1 |

---

## Daten & Eingabe

Nichts zu tun

## Protokollierung & Diagnose

Nichts zu tun

---

## PDF-Verarbeitung

- 🟣 [P3|S] Zentrierte Textgrundlinie in Auswahlfeldern: Metriken aus dem eingebetteten
  Schriftprogramm (hhea bzw. OS/2 usWinAscent/usWinDescent) statt aus dem /FontDescriptor lesen
  - die Reparatur (ADR 0005, Plan `docs/plans/choice-field-appearance-repair/plan.md`) liest
    Ascent/Descent aus dem /FontDescriptor: BerlinType-Regular 969/−287 liefert die
    Zentrierformel +3,506 pt; mit hhea/win-Metriken (1067/−323) käme exakt +3,1805 pt heraus –
    der Wert, den PDF-Editoren schreiben (Beleg: `out/test_Notenzeugnis_manuellAusgefüllt.pdf`,
    Appearance `2 3.1805 Td`)
  - erst umsetzen, wenn die FontDescriptor-Variante visuell nicht überzeugt; Details siehe
    Abschnitt „Fixture evaluation“ im Plan

---

## CLI & Bedienbarkeit

- 🟢 [P2|S] Fehlermeldung für fehlendes `-Data` formatneutral formulieren
  - `FillPdf.ps1` nennt bei fehlendem `-Data` weiterhin die semikolongetrennte CSV-Datei, obwohl auch XLSX unterstützt wird.
  - Meldung an beide Formate anpassen und im Smoke-Test (`test/test_FillPDF.ps1`) mitprüfen.

---

## Fehlerbehandlung

- 🟣 [P3|M] Exceptions genauer definieren und Fehlermeldungen optimieren 

---

## Dokumentation

- 🟣 [P3|S] Die Visualisierungsseiten in `docs/ai-workflow/` für vibe-stack 1.0.0 neu erstellen
  - Die nur für Menschen bestimmten Onboarding-Seiten zeigen noch das AI-Setup vor 1.0.0: Hooks
    `validate-subagent-spawn`, `pester-after-test-engineer`, `review-verdict-notice` und die
    gelöschte `test/Vibe-Config.Tests.ps1` (aktuell: 7 Bash-Hooks in `.vibe/hooks/*.sh`,
    `test/vibe-config.tests.sh`, 6 Personas — siehe ADR 0014).
  - Reine Menschenaufgabe: Agenten dürfen diese Dateien nicht lesen, laden oder bearbeiten
    (Knowledge Map in AGENTS.md).

---

## Technisches

- 🟣 [P3] ImportExcel Modul zu lib hinzufügen?

- ⚫ [P4|M] GitNexus/SQLite-Graph-Spike für Blast-Radius-Abfragen („what breaks if I change X?“)
  - GitNexus (git-natives, SQLite-backed Code-Graph) als Kandidat für Reverse-Traversals spiken —
    erst nach E2/E3 (in ADR 0010 entschieden), kein Teil des approved Baselines; Ergebnis als ADR
    oder Backlog-Vermerk festhalten.

---

## Completed

Abgeschlossene Einträge werden nicht gelöscht, sondern hierher verschoben — mit Verweis auf die
verbindliche Dokumentation (ADR / Spec / Plan), in der die Entscheidung festgehalten ist.

- Vendored NuGet-Pakete in `lib/` mit `Import-iText` → ADR 0001
- XLSX-Eingabe über das externe Modul `ImportExcel` (erste Arbeitsmappe, nur `.xlsx`) → ADR 0003
- Reparatur der Textgrundlinie in Auswahlfeldern (`/Ch`-Appearances nach `SetValue`) → ADR 0005,
  Plan `docs/plans/choice-field-appearance-repair/plan.md` (abgeschlossen)
- Unterstütztes Runtime auf pwsh 7.6 LTS (.NET 10) gepinnt, In-Process-Ausführung → ADR 0006;
  am 2026-12-16 aufgeweicht auf pwsh 7.6 LTS / 7.7.1+ (.NET 11.0.1+), genau .NET 11.0.0
  (pwsh 7.7.0) wird beim Start abgelehnt → ADR 0012, Spec
  `docs/specs/pwsh-771-supported-runtime.md`, Plan
  `docs/plans/pwsh-771-supported-runtime/plan.md`, grünes Verifikationsexperiment
  `docs/analyses/ERROR_setvalue-nre/2026-12-15-pwsh-771-net1101-verification.md`
- Erweiterte Mapping-Syntax: Objekte für `-Mapping`/`-Data`/`-Variables`, Quellen
  `column`/`variable`/`env`/`value`/`concat`/`counter` plus `dateFormat`/`separator`/`map` →
  ADR 0007, Plan `docs/plans/extended-mapping/plan.md` (abgeschlossen)
- Benutzerdefinierte Ausgabedateinamen über reservierten `_fileName`-Schlüssel + `counter` →
  ADR 0009, Spec `docs/specs/output-file-name-template.md`, Plan
  `docs/plans/output-file-name-template/plan.md` (implementiert; Merge hält bis zur Freigabe
  durch einen Menschen an)
- Delegation-Workflow (wann Child-Agent/Subagent, wann eigene Session; Hook-Enforcement) →
  ADR 0011, Spec `docs/specs/delegation-workflow.md`, Referenz `.vibe/references/delegation-workflow.md`;
  Agenten (`.vibe/agents/*.toml`) und Hooks (`.vibe/hooks.toml`) sind durch
  `test/vibe-config.tests.sh` abgedeckt
- AI-Wissensschichten (E1–E9): kuratierter Graph inklusive Entscheidungs-Knoten (ADR/Spec/Plan/
  Analyse), Drift-Prüfung über `sources.sha256`, `ai-workflow.md`, Persona-Preambles,
  Handoff-Template → ADR 0010, Spec `docs/specs/ai-knowledge-layers-and-graphs.md`,
  Plan `docs/plans/ai-knowledge-layers/plan.md`
- AI-Assistentensystem auf vibe-stack 1.0.0 aktualisiert (71 Skills, 6 Personas, 7 Bash-Hooks,
  Bash-Konfig-Guard `test/vibe-config.tests.sh`, Inventar in `.vibe/manifest.json`) → ADR 0014;
  lebende Doku (AGENTS.md, dieser Backlog, Delegations-Spec, kuratierter Graph) am 2026-12-27
  aktualisiert
