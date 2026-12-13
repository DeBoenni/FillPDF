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
| P3 | 4 |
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

Noch keine Ideen.

---

## Technisches

- 🟣 [P3] ImportExcel Modul zu lib hinzufügen?
