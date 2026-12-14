# Ideen-Backlog

Ideen, Erweiterungen und technische Verbesserungen, die für FillPDF in Betracht gezogen werden.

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
| P3 | 5 |
| P4 | 0 |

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

- 🟣 [P3|S] ADR 0011 zum Delegation-Workflow erstellen und Agenten-/Hook-Dokumentation abschließen
  - Spec `docs/specs/delegation-workflow.md` (DRAFT, Entscheidungen zu 40-Zeichen-Spawn-Meldung und
    master-Push-Verbot bereits beschlossen) nach allgemeiner Bestätigung, dass Agenten und Hooks
    funktionieren, in ADR 0011 überführen. Agenten (`.vibe/agents/*.toml`) und Hooks
    (`.vibe/hooks.toml`) sind durch `test/Vibe-Config.Tests.ps1` abgedeckt (aktuell 35 Tests, grün);
    in künftigen Feature-Zyklen weiter testen, ADR bei Bedarf anpassen.
  - Dokumentation des Agenten-/Hook-Setups bei der Gelegenheit prüfen und vervollständigen:
    `AGENTS.md` (Abschnitte `.vibe/agents/`, `explore`, Delegation, Hooks), `.vibe/references/delegation-workflow.md`.

---

## Technisches

- 🟣 [P3] ImportExcel Modul zu lib hinzufügen?

---

## Completed

Abgeschlossene Einträge werden nicht gelöscht, sondern hierher verschoben — mit Verweis auf die
verbindliche Dokumentation (ADR / Spec / Plan), in der die Entscheidung festgehalten ist.

- Vendored NuGet-Pakete in `lib/` mit `Import-iText` → ADR 0001
- XLSX-Eingabe über das externe Modul `ImportExcel` (erste Arbeitsmappe, nur `.xlsx`) → ADR 0003
- Reparatur der Textgrundlinie in Auswahlfeldern (`/Ch`-Appearances nach `SetValue`) → ADR 0005,
  Plan `docs/plans/choice-field-appearance-repair/plan.md` (abgeschlossen)
- Unterstütztes Runtime auf pwsh 7.6 LTS (.NET 10) gepinnt, In-Process-Ausführung → ADR 0006
- Erweiterte Mapping-Syntax: Objekte für `-Mapping`/`-Data`/`-Variables`, Quellen
  `column`/`variable`/`env`/`value`/`concat`/`counter` plus `dateFormat`/`separator`/`map` →
  ADR 0007, Plan `docs/plans/extended-mapping/plan.md` (abgeschlossen)
- Benutzerdefinierte Ausgabedateinamen über reservierten `_fileName`-Schlüssel + `counter` →
  ADR 0009, Spec `docs/specs/output-file-name-template.md`, Plan
  `docs/plans/output-file-name-template/plan.md` (implementiert; Merge hält bis zur Freigabe
  durch einen Menschen an)
