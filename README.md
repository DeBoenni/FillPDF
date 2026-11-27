# FillPDF

FillPDF füllt die AcroForm-Formularfelder einer PDF-Vorlage mit Werten aus einer
semikolongetrennten CSV-Datei oder einer Excel-Arbeitsmappe (`.xlsx`) und schreibt je Datenzeile
ein ausgefülltes PDF. Weil iText die Werte in die vorhandenen Felder schreibt, statt Text auf die
Seite zu zeichnen, bleiben Schriftart, Größe, Farbe und Ausrichtung der Felder erhalten.

Das Werkzeug besteht aus dem Einstiegsskript `FillPdf.ps1` und sechs Funktionen unter
`functions/`. iText 9.8.1.1 und seine Abhängigkeiten liegen entpackt in `lib/`; XLSX-Dateien
liest das PowerShell-Modul `ImportExcel`. Für iText gibt es keinen Paketmanager, keinen
Build-Schritt und keinen Netzwerkzugriff zur Laufzeit.

## Funktionsumfang

Enthalten:

- Datendateien als CSV (semikolongetrennt, Codierung wählbar) oder als Excel-Arbeitsmappe
  (`.xlsx`, erstes Arbeitsblatt), ausgewählt über die Dateiendung
- eine Ausgabe-PDF je Datenzeile, mit den Feldformatierungen der Vorlage
- JSON-Mapping mit der Richtung PDF-Feldname → Spaltenname der Datendatei, geprüft gegen die
  Vorlage, bevor die erste Datei geschrieben wird
- Checkbox- und Radiofelder in PDF-Namensnotation (`/Yes`, `/Off`)
- wahlweise geglättete Ausgabe (Standard) oder bearbeitbares AcroForm (`-NoFlatten`)
- explizite Codierung der CSV-Datendatei (`-EncodingName`)

Nicht enthalten:

- Excel-Eingabe aus `.xls` oder `.xlsm`; XLSX wird ausschließlich über das erste Arbeitsblatt
  gelesen, eine Blattauswahl gibt es nicht ([ADR 0003](docs/adr/0003-add-xlsx-import-with-importexcel.md))
- andere Mapping-Formate als JSON
- PDF-Signatur (die BouncyCastle-Pakete sind bewusst nicht gebündelt, siehe
  [ADR 0001](docs/adr/0001-lib-nuget-vendoring-and-import.md))
- eine Größenbegrenzung für Eingabedateien (siehe
  [ADR 0002](docs/adr/0002-input-size-cap-deferred.md))
- Logdateien; alle Rückmeldungen gehen auf die Konsole

## Voraussetzungen

- PowerShell 7 oder neuer (`#Requires -Version 7.0`). Geprüft ist der Lauf mit pwsh 7.7 unter
  Windows; andere Plattformen sind nicht getestet.
- Für CSV-Datendateien sonst nichts: die iText-Assemblies und ihre Abhängigkeiten werden aus
  `lib/` geladen.
- Für XLSX-Datendateien zusätzlich das PowerShell-Modul `ImportExcel`. Fehlt es, bricht der Lauf
  mit einer Meldung ab, bevor eine PDF geschrieben wird. FillPDF installiert oder aktualisiert
  das Modul nicht selbst; es wird einmalig aus der PowerShell Gallery bezogen und gepflegt:

  ```powershell
  Install-Module ImportExcel -Scope CurrentUser
  Get-Module -ListAvailable ImportExcel
  ```

  Reine CSV-Läufe kommen ohne dieses Modul aus.

## Schnellstart

```powershell
git clone https://github.com/DeBoenni/FillPDF.git
cd FillPDF
pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data test/test-data/data.csv `
    -Mapping test/test-mapping/mapping.json -OutputDir out
```

Der Lauf füllt die Felder der Vorlage mit der einen Datenzeile aus `test/test-data/data.csv`,
schreibt `out/test_filled_1.pdf` und endet mit Exitcode 0.

Eine Excel-Arbeitsmappe als Datenquelle funktioniert genauso, sobald `ImportExcel` installiert ist:

```powershell
pwsh -File FillPdf.ps1 -Template test/pdf-templates/test_Notenzeugnis.pdf `
    -Data test/test-data/test_Notenzeugnis.xlsx `
    -Mapping test/test-mapping/mapping_Notenzeugnis.json -OutputDir out
```

Die Ausgaben heißen `test_Notenzeugnis_filled_<Zeilennummer>.pdf`; wie viele entstehen, gibt die
Zahl der Datenzeilen im ersten Arbeitsblatt vor.

## Verwendung

```text
pwsh -File FillPdf.ps1 -Template <vorlage.pdf> -Data <daten.csv|daten.xlsx> -Mapping <mapping.json>
                        [-OutputDir <ordner>] [-EncodingName <codierung>] [-NoFlatten]
```

| Parameter       | Pflicht | Standard             | Bedeutung                                                                 |
|-----------------|---------|----------------------|---------------------------------------------------------------------------|
| `-Template`     | ja      | –                    | AcroForm-PDF-Vorlage. Wird nur gelesen, nie überschrieben.                |
| `-Data`         | ja      | –                    | Datendatei: `.csv` (semikolongetrennt) oder `.xlsx` (erstes Arbeitsblatt), eine Datenzeile je Ausgabedokument. |
| `-Mapping`      | ja      | –                    | JSON-Datei: PDF-Feldname → Spaltenname der Datendatei.                    |
| `-OutputDir`    | nein    | `out\` im Projektordner | Zielverzeichnis; wird angelegt, falls es fehlt.                       |
| `-EncodingName` | nein    | `utf-8`              | Codierung der CSV-Datei, z. B. `windows-1252` oder `iso-8859-1`; bei XLSX ohne Wirkung. |
| `-NoFlatten`    | nein    | aus                  | Lässt das AcroForm der Ausgaben bearbeitbar, statt es zu glätten.          |

Ohne `-OutputDir` landen die Ergebnisse in `out\` neben `FillPdf.ps1` — nicht im aktuellen
Arbeitsverzeichnis.

### Datendatei

Das Format bestimmt die Endung von `-Data`; der Dateiinhalt wird nicht inspiziert:

| Endung  | Gelesen von          | Regeln                                                  |
|---------|----------------------|---------------------------------------------------------|
| `.csv`  | `Import-SemicolonCsv`| semikolongetrennt, Kopfzeile, `-EncodingName` wirksam   |
| `.xlsx` | `Read-ExcelData`     | erstes Arbeitsblatt, erste Zeile = Spaltennamen         |

Jede andere Endung ist ein Fehler; FillPDF fällt nicht auf einen anderen Leser zurück.

#### CSV

- Trennzeichen ist das Semikolon; die erste nicht leere Zeile ist die Kopfzeile mit den
  Spaltennamen, jede weitere nicht leere Zeile ergibt ein Ausgabedokument.
- Werte, die ein Semikolon enthalten, stehen wie in CSV üblich in Anführungszeichen (`"a;b"`).
- Eine Datei ohne Datenzeile unter der Kopfzeile ist ein Fehler.
- `-EncodingName` gilt nur für `-Data`. Für Codepages wie `windows-1252` registriert das Skript
  den `CodePagesEncodingProvider`; UTF-8-Dateien mit BOM werden korrekt gelesen.

#### XLSX

- Gelesen wird ausschließlich das erste Arbeitsblatt der Arbeitsmappe; weitere Blätter bleiben
  unberücksichtigt, und es gibt keinen Parameter für die Blattauswahl.
- Die erste Zeile des Arbeitsblatts enthält die Spaltennamen, jede weitere Zeile mit Inhalt
  ergibt ein Ausgabedokument.
- Ein Arbeitsblatt ohne Datenzeile ist ein Fehler.
- `-EncodingName` hat keine Wirkung; XLSX speichert Text unabhängig von der CSV-Codierung.
- `.xls` und `.xlsm` werden nicht unterstützt; solche Dateien müssen vorher als `.xlsx` oder
  CSV gespeichert werden.
- Zellwerte gelten als Daten: FillPDF interpretiert sie nicht, sondern schreibt sie über das
  Mapping als Zeichenketten in die Formularfelder.

### Mapping-Datei

Die Richtung ist festgelegt: **Schlüssel = PDF-Feldname**, **Wert = Spaltenname der
Datendatei** — die Spalte darf aus einer CSV-Datei oder aus dem ersten Arbeitsblatt einer
XLSX-Arbeitsmappe stammen.

```json
{
  "Textfeld 1": "LangerText",
  "Markierfeld 1": "MarkierungHier",
  "Markierfeld 2": "MarkierungDa",
  "Textfeld 2": "ComicText",
  "Kombinationsfeld 1": "Auswahl"
}
```

Zu diesem Mapping passt die Kopfzeile in `test/test-data/data.csv`:
`LangerText;MarkierungHier;MarkierungDa;ComicText;Auswahl`.

Regeln:

- Jedes gemappte PDF-Feld muss in der Vorlage existieren; sonst bricht der Lauf ab, bevor eine
  Datei geschrieben wird.
- Fehlt eine gemappte Spalte in der Datendatei, bricht der Lauf mit einer Fehlermeldung ab.
- PDF-Felder ohne Mapping-Eintrag bleiben leer; das Skript nennt sie beim Start.
- Spalten der Datendatei ohne Mapping-Eintrag werden ignoriert.
- Leere Zellen werden als leere Zeichenkette gesetzt.
- Checkbox- und Radiofelder erwarten PDF-Namensnotation (`/Yes`, `/Off`). Bei `/Btn`-Feldern
  entfernt das Skript den führenden Schrägstrich, damit der Wert zum Appearance-State passt.

Die Feldnamen einer Vorlage lassen sich direkt auslesen:

```powershell
. ./functions/Import-iText.ps1
. ./functions/Get-PdfFieldNames.ps1
Import-iText | Out-Null
Get-PdfFieldNames -Path ./test/pdf-templates/test.pdf
```

Für `test/pdf-templates/test.pdf` sind das `Kombinationsfeld 1`, `Markierfeld 1`, `Markierfeld 2`,
`Textfeld 1` und `Textfeld 2`.

## Ablauf eines Laufs

```text
PDF-Vorlage + Datendatei (CSV oder XLSX) + mapping.json → Feldwerte je Zeile → iText füllt das AcroForm → eine PDF je Zeile
```

1. Pflichtparameter prüfen, dann `-Template`, `-Data` und `-Mapping` als Dateien auflösen.
2. Mapping-JSON lesen; ein leeres Mapping ist ein Fehler.
3. `functions/*.ps1` dot-sourcen und iText über `Import-iText` laden.
4. Feldnamen der Vorlage lesen und das Mapping dagegen prüfen.
5. Ausgabeverzeichnis anlegen und die Datendatei anhand ihrer Endung einlesen (`.csv` über
   `Import-SemicolonCsv`, `.xlsx` über `Read-ExcelData`).
6. Je Datenzeile die Werte mappen, die PDF schreiben und die Zeile auf der Konsole ausgeben.

## Ausgabe

- Dateiname: `<Vorlagenname>_filled_<Zeilennummer>.pdf`; die Nummer zählt die Datenzeilen ab 1
  (ohne Kopfzeile, ohne Leerzeilen) — unabhängig davon, ob die Zeilen aus CSV oder XLSX stammen.
- Standardmäßig geglättet: die Werte stehen fest im PDF, das AcroForm ist entfernt. Mit
  `-NoFlatten` bleiben die Felder bearbeitbar.
- Gleichnamige Dateien eines früheren Laufs werden überschrieben; Dateien, die ein größerer
  früherer Lauf erzeugt hat, bleiben liegen.
- Konsole: eine Zeile je Datensatz (`Row 1: filled 5 field(s), saved to '...'`) und eine
  Abschlusszeile mit der Anzahl der geschriebenen PDFs. `-Verbose` zeigt zusätzlich die
  geladenen Assemblies.
- Exitcode 0, wenn jede Zeile geschrieben wurde; 1 bei ungültiger Eingabe oder einer
  fehlgeschlagenen Zeile. Meldungen gehen als `Error: ...` an stderr und enthalten keine
  Feldwerte. Bereits geschriebene PDFs bleiben liegen.

## Fehlerfälle

| Meldung (Auszug) | Ursache |
|---|---|
| `missing -Template: path to the PDF form template is required` | Pflichtparameter fehlt (analog `-Data`, `-Mapping`) |
| `template PDF not found: '<pfad>'` | Datei existiert nicht (analog `data file not found`, `mapping file not found`) |
| `mapping file has no entries: '<pfad>'` | Mapping-JSON ist leer |
| `mapping refers to field(s) not present in the PDF: ...` | Feldname im Mapping kommt in der Vorlage nicht vor |
| `no AcroForm fields found in template: '<pfad>'` | Vorlage hat keine Formularfelder |
| `output directory path is a file: '<pfad>'` | `-OutputDir` zeigt auf eine Datei |
| `no data rows found in '<pfad>'` | CSV enthält nur eine Kopfzeile, oder das XLSX-Arbeitsblatt hat nur eine Kopfzeile |
| `Failed importing the Excel workbook '<pfad>' ... No column headers found on top row '1'` | XLSX-Arbeitsblatt ohne Kopfzeile, z. B. eine leere Arbeitsmappe |
| `unsupported data file format: '.xls'; supported formats are .csv and .xlsx` | `-Data` endet nicht auf `.csv` oder `.xlsx` |
| `required PowerShell module 'ImportExcel' not found` | XLSX-Lauf ohne installiertes `ImportExcel` |
| `mapped columnName 'x' (for field 'y') not found in data row` | gemappte Spalte fehlt in der Datendatei |
| `Exception calling ".ctor" ... "PDF header not found."` | Datei unter `-Template` ist keine PDF |

Fehler von iText werden unverändert weitergegeben und erscheinen daher in ihrer .NET-Form. Die
Meldung zum fehlenden `-Data` nennt die CSV-Datei; sie erscheint unverändert auch bei
XLSX-Läufen.

## Projektstruktur

| Pfad          | Zweck                                                                                   |
|---------------|-----------------------------------------------------------------------------------------|
| `FillPdf.ps1` | Einstiegspunkt: validiert die Eingaben, lädt `functions/`, schreibt eine PDF je Zeile    |
| `functions/`  | eine Datei je Funktion, siehe unten                                                     |
| `lib/`        | iText 9.8.1.1 samt transitiver Abhängigkeiten — 53 entpackte NuGet-Pakete               |
| `test/`       | Smoke-Test-Harness, Pester-Tests und synthetische Fixtures unter `test/pdf-templates/`, `test/test-data/` und `test/test-mapping/` |
| `docs/adr/`   | Architektur-Entscheidungen (ADRs)                                                        |
| `out/`        | Standard-Ausgabeverzeichnis, per `.gitignore` ausgeschlossen                            |
| `.vibe/`      | Skills, Referenzen und Personas für die Arbeit mit KI-Agenten; nicht Teil der Laufzeit   |
| `AGENTS.md`   | Konventionen, Layout und Kommandos für Menschen und Agenten                             |

## Funktionen

| Funktion               | Aufgabe                                                                                                                                         | Rückgabe                                         |
|------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------|
| `Import-iText`         | lädt die iText-Assemblies aus `lib/` (je Paket der beste ladbare TFM-Ordner, `itext.commons` zuerst) und registriert einen `AssemblyResolve`-Fallback für transitive Abhängigkeiten; mehrfaches Aufrufen ist unbedenklich | Namen der geladenen Assemblies                   |
| `Import-SemicolonCsv`  | liest die semikolongetrennte CSV in der angegebenen Codierung                                                                                   | ein Objekt je Datenzeile (Spalte = Eigenschaft)  |
| `Read-ExcelData`       | liest das erste Arbeitsblatt einer XLSX-Arbeitsmappe über das Modul `ImportExcel`; fehlende Datei, fehlendes Modul und ein Blatt ohne Datenzeilen sind Fehler | ein Objekt je Datenzeile (Spalte = Eigenschaft)  |
| `Get-PdfFieldNames`    | liest die AcroForm-Feldnamen einer PDF, rein lesend                                                                                             | sortierte Feldnamen; leer, wenn kein AcroForm    |
| `ConvertTo-FieldMap`   | übersetzt eine Datenzeile über das Mapping in PDF-Feldname → Wert                                                                                | `[ordered]`-Hashtabelle                          |
| `Set-PdfFormFields`    | prüft die Feldnamen, setzt die Werte, glättet optional und schreibt die Ausgabe-PDF                                                              | keine; schreibt die Datei                        |

`Get-PdfFieldNames` und `Set-PdfFormFields` setzen voraus, dass `Import-iText` zuvor gelaufen
ist.

## Tests

Smoke-Test des Einstiegspunkts — startet `FillPdf.ps1` als Kindprozess, prüft Exitcodes,
geschriebene Dateien, beide Ausgabemodi, zwei Fehlerpfade, liest die Feldwerte zurück und
vergleicht die Prüfsumme der Vorlage:

```powershell
pwsh -File test/test_FillPDF.ps1
```

Unit-Tests (Pester 5 oder neuer, geprüft mit 6.2):

```powershell
Invoke-Pester -Path ./test
```

Beide Läufe kommen ohne Netzwerk aus: sie verwenden die Assemblies aus `lib/` und schreiben in
temporäre Verzeichnisse, nie nach `out/`. Fehlt Pester, lässt es sich mit
`Install-Module Pester -Scope CurrentUser` nachinstallieren. `Read-ExcelData.Tests.ps1` setzt
zusätzlich das Modul `ImportExcel` voraus, weil es seine Testarbeitsmappen damit schreibt und
liest; ohne dieses Modul scheitern die vier XLSX-Tests, der übrige Lauf bleibt davon unberührt.

Fixtures:

- `test/pdf-templates/test.pdf` mit `test/test-data/data.csv` und `test/test-mapping/mapping.json`
  — Felder `Textfeld 1`/`2`, `Markierfeld 1`/`2`, `Kombinationsfeld 1`; Grundlage des
  Smoke-Tests.
- `test/pdf-templates/test1.pdf` mit `test/test-data/data1.csv` und
  `test/test-mapping/mapping1.json` — zweite Vorlage mit Comic-Sans- und Langtextfeldern für
  manuelle Läufe; nicht Teil des automatisierten Harness.
- `test/pdf-templates/test_Notenzeugnis.pdf` mit `test/test-data/test_Notenzeugnis.xlsx` und
  `test/test-mapping/mapping_Notenzeugnis.json` — größere Vorlage als Beispiel für den
  XLSX-Import; nicht Teil des automatisierten Harness.

Alle Fixtures sind synthetisch und enthalten keine echten Personendaten.

## Dokumentation

- [ADR 0001](docs/adr/0001-lib-nuget-vendoring-and-import.md) — NuGet-Pakete entpackt in
  `lib/` bündeln und über `Import-iText` laden.
- [ADR 0002](docs/adr/0002-input-size-cap-deferred.md) — Eingabedateien bleiben unbegrenzt; ein
  Opt-in-Parameter ist vorgesehen, falls der Bedarf entsteht.
- [ADR 0003](docs/adr/0003-add-xlsx-import-with-importexcel.md) — XLSX-Eingabe über das Modul
  `ImportExcel`, nur erstes Arbeitsblatt, nur `.xlsx`, CSV bleibt unverändert nutzbar.
- [docs/BACKLOG.md](docs/BACKLOG.md) — Ideen und Erweiterungen in Prüfung, mit Status,
  Priorität und offenen Fragen.

## Entwicklung

- Konventionen stehen in [AGENTS.md](AGENTS.md): eine Funktion je Datei mit Comment-based Help,
  `[CmdletBinding()]`, `-LiteralPath` für Pfade von außen, `$ErrorActionPreference = 'Stop'` in
  Skripten, iText-Typen erst nach `Import-iText`.
- Jede Verhaltensänderung bekommt einen Test, der ohne sie fehlschlägt; dazu laufen
  `Invoke-Pester -Path ./test` und `pwsh -File test/test_FillPDF.ps1`.
- Designentscheidungen werden als fortlaufend nummerierte ADRs in `docs/adr/` festgehalten.
- Pakete unter `lib/` werden nicht gepatcht, sondern als Ganzes ersetzt und gegen die
  `.nupkg.sha512` geprüft (Vorgehen in ADR 0001).

## Sicherheit und Daten

- PDF, Datendateien (CSV und XLSX), Mapping und alle Pfade gelten als nicht vertrauenswürdig:
  Pfade werden geprüft und aufgelöst, Feldnamen gegen die Vorlage validiert, Zell- und
  Feldwerte ausschließlich als Zeichenketten verwendet. Es gibt kein `Invoke-Expression` auf
  Eingabedaten.
- Die Vorlage wird nie überschrieben; geschrieben wird ausschließlich in `-OutputDir`.
- Fehlermeldungen gehen an stderr, ohne Feldwerte und ohne Stacktrace.
- Eingaben sind nicht größenbegrenzt ([ADR 0002](docs/adr/0002-input-size-cap-deferred.md)):
  eine defekte oder feindliche PDF kostet Parse-Zeit und Speicher, statt früh abgelehnt zu
  werden. FillPDF ist ein lokales Einzelplatz-Werkzeug und nicht als Dienst für fremde Uploads
  gedacht.
- Echte Daten und ausgefüllte PDFs gehören nicht ins Repository; `out/` und `*.log` sind per
  `.gitignore` ausgeschlossen.
- Das Modul `ImportExcel` gehört nicht zum Repository: FillPDF liefert es nicht mit, installiert
  es nicht und aktualisiert es nicht. Es wird erst beim XLSX-Lauf geladen; Installation und
  Aktualisierung liegen beim Nutzer, der damit auch die Version dieses Parsers verantwortet.
- iText steht unter AGPL v3. Die Lizenzdateien liegen in `lib/itext.9.8.1.1/` (`LICENSE.md`,
  `gnu-agpl-v3.0.md`); wer FillPDF weitergibt oder als Dienst betreibt, muss die Bedingungen
  der AGPL erfüllen.
