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
| P3 | 0 |
| P4 | 0 |

---

## Daten & Eingabe

Noch keine Ideen.

## Protokollierung & Diagnose

- 🟢 [P2|M] Strukturierte Protokollierung
  - Persistente Protokollierung für FillPDF-Läufe hinzufügen.
  - Ziel:
    - Genügend Informationen aufzeichnen, um Batch-Läufe nachvollziehen und Fehler analysieren zu können, ohne sensible Quelldaten offenzulegen.
  - Protokollinformationen:
    - Eingabedatei
    - Mapping-Datei
    - Ausgabepfad
    - Anzahl verarbeiteter Zeilen
    - erfolgreiche/fehlgeschlagene Zeilen
    - Fehler
    - Zeilenkennungen oder -indizes
    - Niemals Feldwerte oder vollständige Zeilendaten protokollieren.
  - Überlegungen
    - Optionaler Parameter `-LogFile`.
    - `Information` als standardmäßige Protokollstufe.
    - `Verbose`/`Debug` für zusätzliche technische Informationen.
    - Die Fehlerbehandlung und die Exitcodes bleiben maßgeblich.
- Offene Fragen
  - PowerShell-Transkript oder eigener Logger?
  - Zeitgestempelte Protokolldatei pro Lauf oder fortlaufend ergänzte Protokolldatei?

---

## PDF-Verarbeitung

- 🔴 [P0|S] Prüfen, dass alle benötigten Arten von PDF-Feldern korrekt gefüllt werden
  - iText erwartet für bestimmte Feldtypen bestimmte Werte, die entsprechend aus den Daten ermittelt werden müssen
    - Bspw.: Buttons erwarten /Yes oder /Off

---

## CLI & Bedienbarkeit

Noch keine Ideen.

---

## Fehlerbehandlung

- 🟢 [P2|L] Ordentliches Exception-Handling

---

## Dokumentation

- 🔴 [P0|S] Dokumentationen aktualisieren hinsichtlich der hinzugefügten Excel-Funktionalität

---

## Technisches

- 🔴 [P0] Manchmal tritt nach mehrmaligen Aufrufen folgender Fehler auf:
  -  Error: Exception calling "SetValue" with "1" argument(s): "Object reference not set to an instance of an object."