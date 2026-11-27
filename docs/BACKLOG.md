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
| P0 | 2 |
| P1 | 1 |
| P2 | 4 |
| P3 | 0 |
| P4 | 0 |

---

## Daten & Eingabe

- 🔴 [P0|S] gelesene Datumswerte aus Excel-Tabellen müssen in folgendem Format in ein PDF-Feld geschrieben werden: dd.MM.yyyy
  - bestätigt (2026-11-27): Datumswerte landen derzeit als kulturspezifische .NET-DateTime-Strings
    in den Feldern, z. B. `11/27/2026 00:00:00` statt `27.11.2026` – Beleg in
    `docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`,
    Abschnitt „Side observations"
- 🟠 [P1] Sollte das Programm eine Art Übersetzungsschicht für bestimmte Werte für Buttons oder ähnliches beinhalten?
  - iText erfordert bei Buttons (Radiobuttons, Checkboxes uvm.) bestimmte Werte
  - soll der Anwender gezwungen sein, in seinen Tabellen genau diese Werte schreiben zu müssen?
  - soll das Programm nach dem Lesen der Daten aus einer Tabelle und dem vor dem Übertragen in die pdf-Felder bestimmte Werte als eine Art Platzhalter sehen und dann "/Yes" stattdessen eintragen?
  - oder soll es unterstützt werden, dass man nicht unbedingt einen Pfad zu einer Datei angibt aus der die Daten gelesen werden, sondern auch direkt ein passendes Objekt mit den Daten übergeben kann?
  - Beleg (2026-11-27), dass auch Auswahlfelder von einer Übersetzungsschicht betroffen wären: in
    /Ch-Felder wird der Rohwert aus der Tabelle geschrieben (HJ = „2"), nicht der Optionstext
    („2."); iText rendert den Rohwert – siehe
    `docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`,
    Abschnitt „Side observations"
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

- 🔴 [P0|S] Format ausgefüllter PDF-Felder
  - manchmal ist der Text in einem Auswahlfeld verschoben, es muss ergründet werden wieso
    - tritt im Dokument test_Notenzeugnis.pdf bei dem Feld Halbjahr auf
    - Ursache ermittelt (2026-11-27) – Analyse mit reproduzierbarem Prüfskript:
      `docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`
      - iText zentriert bei /Ch-Feldern eine Zeilenbox von ~15,8 pt (BerlinType 10,5) und setzt
        die Textgrundlinie auf „Höhe/2 − 7,9 pt"; in den nur ~14,2 pt hohen Auswahlfeldern der
        Vorlage liegt sie damit bei −0,8 pt unterhalb der Unterkante (manuell gefüllt: +3,2 pt) –
        der Text ist ~4 pt nach unten verschoben und wird unten abgeschnitten
      - betrifft alle vier Auswahlfelder (Halbjahr, Bezirk, Entscheidung, Fremdsprache),
        unabhängig vom Wert; Textfelder werden korrekt platziert; Auslöser ist die Feldhöhe,
        nicht die /Ff-Flags (das korrekt gerenderte Kombinationsfeld in test.pdf ist 19,3 pt hoch)
      - noch offen: der Fix (Varianten in der Analyse unter „Fix candidates")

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
