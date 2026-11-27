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
| P0 | 1 |
| P1 | 1 |
| P2 | 4 |
| P3 | 0 |
| P4 | 0 |

---

## Daten & Eingabe

- 🟠 [P1] Sollte das Programm eine Art Übersetzungsschicht für bestimmte Werte für Buttons oder ähnliches beinhalten?
  - iText erfordert bei Buttons (Radiobuttons, Checkboxes uvm.) bestimmte Werte
  - soll der Anwender gezwungen sein, in seinen Tabellen genau diese Werte schreiben zu müssen?
  - soll das Programm nach dem Lesen der Daten aus einer Tabelle und dem vor dem Übertragen in die pdf-Felder bestimmte Werte als eine Art Platzhalter sehen und dann "/Yes" stattdessen eintragen?
  - oder soll es unterstützt werden, dass man nicht unbedingt einen Pfad zu einer Datei angibt aus der die Daten gelesen werden, sondern auch direkt ein passendes Objekt mit den Daten übergeben kann? 
- 🟢 [P2] Soll für den Excel-Import im Hauptskript schon die Verfügbarkeit des Moduls "ImportExcel" geprüft werden und falls nötig importiert werden?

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
  - manchmal ist der Text in einem Auswahlfeld verschoben, es muss ergründet werden wieso
    - tritt im Dokument test_Notenzeugnis.pdf bei dem Feld Halbjahr auf

---

## CLI & Bedienbarkeit

- 🟢 [P2|S] Fehlermeldung für fehlendes `-Data` formatneutral formulieren
  - `FillPdf.ps1` nennt bei fehlendem `-Data` weiterhin die semikolongetrennte CSV-Datei, obwohl auch XLSX unterstützt wird.
  - Meldung an beide Formate anpassen und im Smoke-Test (`test/test_FillPDF.ps1`) mitprüfen.

---

## Fehlerbehandlung

- 🟢 [P2|L] Exception-Handling, anstatt Fehler nur in die Konsole zu schreiben

---

## Dokumentation

Noch keine Ideen.

---

## Technisches

Noch keine Ideen.
