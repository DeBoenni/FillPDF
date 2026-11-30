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
| P2 | 5 |
| P3 | 1 |
| P4 | 0 |

---

## Daten & Eingabe

- 🔴 [P0] Mapping Parameter sollte entweder einen Pfad zu einer JSON-Datei, oder eine  Variable mit JSON Inhalten akzeptieren
  - **umgesetzt (2026-11-29)** auf `feature/extended-mapping`: `-Mapping`, `-Data` und `-Variables`
    akzeptieren Pfad | JSON-Zeichenkette | Objekt — ADR 0007, Plan
    `docs/plans/extended-mapping/plan.md` (Eintrag bleibt bis zur ausdrücklichen
    Freigabe zum Entfernen stehen, inkl. P0-Zähler)
- 🔴 [P0] Komplexeres Mapping supporten:
  - im Prinzip soll mapping.json vorgeben, wie PDF Felder aussehen sollen
    - mit welchen Werten aus der Tabelle es gefüllt werden soll
    - Datumsformat des Inhaltes des Feldes soll vorgegeben werden können
    - eröffnet die Möglichkeit in Zukunft, weitere Eigenschaften fürs PDF-Feld festzulegen
    - es soll die Möglichkeit geben ein PDF-Feld auch mit Werten zu füllen, die nicht aus einer Tabelle kommen, sondern
    aus Werten die aus der Laufzeitumgebung entstehen und dann als Variablen
      - wie das genau unterstützt werden soll, muss noch disktiert werden
  - **umgesetzt (2026-11-29)** auf `feature/extended-mapping`: pro Feld Quelle
    `column`/`variable`/`env`/`value`/`concat` plus Modifikatoren `dateFormat`,
    `separator`, `map` — ADR 0007, Plan `docs/plans/extended-mapping/plan.md`
- 🔴 [P0|M] gelesene Datumswerte aus Excel-Tabellen müssen in folgendem Format in ein PDF-Feld geschrieben werden: dd.MM.yyyy
  - **umgesetzt (2026-11-29)** auf `feature/extended-mapping` via pro-Feld-`dateFormat`
    im Mapping (`{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }`) — ADR 0007
  - bestätigt (2026-11-27): Datumswerte landen derzeit als kulturspezifische .NET-DateTime-Strings
    in den Feldern, z. B. `11/27/2026 00:00:00` statt `27.11.2026` – Beleg in
    `docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`,
    Abschnitt „Side observations"
  - Entscheidung (2026-11-28): Lösung über den P0-Eintrag „Komplexeres Mapping
    supporten" (Option C: pro Feld eigenes Datumsformat im Mapping); eine
    vollständige Option-A-Implementierung (globales `-DateFormat` an `FillPdf.ps1`
    und `ConvertTo-FieldMap`) liegt auf dem Branch `feature/date-format-parameter`
    @ `7665628` — Plan: `docs/plans/date-format-parameter/plan.md`, ADR 0006
- 🟠 [P1] Übersetze Daten aus Tabellen zu spezifische Werte für Buttons etc.?
  - iText erfordert bei Buttons (Radiobuttons, Checkboxes uvm.) bestimmte Werte
  - soll der Anwender gezwungen sein, in seinen Tabellen genau diese Werte schreiben zu müssen?
  - soll das Programm nach dem Lesen der Daten aus einer Tabelle und dem vor dem Übertragen in die pdf-Felder bestimmte Werte als eine Art Platzhalter sehen und dann "/Yes" stattdessen eintragen?
  - oder soll es unterstützt werden, dass man nicht unbedingt einen Pfad zu einer Datei angibt aus der die Daten gelesen werden, sondern auch direkt ein passendes Objekt mit den Daten übergeben kann?
  - Beleg (2026-11-27), dass auch Auswahlfelder von einer Übersetzungsschicht betroffen wären: in
    /Ch-Felder wird der Rohwert aus der Tabelle geschrieben (HJ = „2"), nicht der Optionstext
    („2."); iText rendert den Rohwert – siehe
    `docs/analyses/ERROR_choice-field-appearance-shift/2026-11-27-choice-field-appearance-shift.md`,
    Abschnitt „Side observations"
- 🟢 [P2] Soll für den Excel-Import im Hauptskript schon die Verfügbarkeit des Moduls "ImportExcel" geprüft werden und ein Import-Versuch unternommen werden?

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

- 🟢 [P2|S] GUI für FillPDF als Design + Proof of Concept
  - Anforderung: Drag & Drop / Dateidialog für Vorlage, Datendatei (CSV/XLSX) und Mapping; optionaler Tabellen-Editor für manuelle Daten bzw. Einfügen aus anderen Quellen; wählbares Ausgabeverzeichnis; Vorschau der erzeugten PDFs
  - **Design + PoC (2026-11-30)** auf `vibe/gui-poc-1e271f`: ADR 0008 (PowerShell 7 + WPF/XAML; die GUI lädt iText nie im eigenen Prozess, alle PDF-Arbeit läuft in pwsh-Kindprozessen — ADR 0004), Plan `docs/plans/gui-poc/plan.md`, PoC `gui/FillPdfGui.ps1` + `gui/FillPdfGui.xaml`
  - Entscheidung Tabellen-Editor: ja — DataGrid mit TSV-Einfügen aus der Zwischenablage; unbearbeitete Datendatei wird 1:1 als `-Data` durchgereicht, bearbeitete Tabelle als temporäre Semikolon-CSV
  - Vorschau im PoC: Ergebnisliste + Öffnen im System-Viewer; eingebetteter eigener PDF-Viewer (WebView2 oder vendorte Render-Engine à la ADR 0001) bleibt offen
  - Offen: manuelle Verifikation des PoC auf Windows (siehe Plan), danach ADR 0008 auf Accepted heben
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

- 🟣 [P3] ImportExcel Modul zu lib hinzufügen?
