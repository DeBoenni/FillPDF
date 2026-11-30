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
  Vorlage, bevor die erste Datei geschrieben wird; erweitert um pro-Feld-Quellen
  (`column`/`variable`/`env`/`value`/`concat`) und Modifikatoren (`dateFormat`, `separator`,
  `map`) sowie Pfad-, JSON-Zeichenketten- und Objekteingaben für `-Mapping`/`-Data`/`-Variables`
  ([ADR 0007](docs/adr/0007-extended-mapping-schema.md))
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
pwsh -File FillPdf.ps1 -Template <vorlage.pdf> -Data <daten.csv|daten.xlsx|json|objekt> -Mapping <mapping.json|json|objekt>
                        [-Variables <objekt|json|pfad>] [-OutputDir <ordner>] [-EncodingName <codierung>] [-NoFlatten]
```

| Parameter       | Pflicht | Standard             | Bedeutung                                                                 |
|-----------------|---------|----------------------|---------------------------------------------------------------------------|
| `-Template`     | ja      | –                    | AcroForm-PDF-Vorlage. Wird nur gelesen, nie überschrieben.                |
| `-Data`         | ja      | –                    | Datenquelle: Pfad zu `.csv` (semikolongetrennt) oder `.xlsx` (erstes Arbeitsblatt), rohe JSON-Zeichenkette mit den Zeilen oder Objekt (Array von Zeilenobjekten bzw. ein einzelnes Objekt = eine Zeile); eine Datenzeile je Ausgabedokument. |
| `-Mapping`      | ja      | –                    | Mapping-Quelle: Pfad zu einer JSON-Datei, rohe JSON-Zeichenkette oder Objekt — siehe „Mapping“ ([ADR 0007](docs/adr/0007-extended-mapping-schema.md)). |
| `-Variables`    | nein    | –                    | Pro-Lauf-Werte als Objekt, JSON-Zeichenkette oder JSON-Datei; für Mapping-Einträge mit der Quelle `{ "variable": "…" }`. |
| `-OutputDir`    | nein    | `out\` im Projektordner | Zielverzeichnis; wird angelegt, falls es fehlt.                       |
| `-EncodingName` | nein    | `utf-8`              | Codierung der CSV-Datei, z. B. `windows-1252` oder `iso-8859-1`; bei XLSX und Objekteingaben ohne Wirkung. |
| `-NoFlatten`    | nein    | aus                  | Lässt das AcroForm der Ausgaben bearbeitbar, statt es zu glätten.          |

Ohne `-OutputDir` landen die Ergebnisse in `out\` neben `FillPdf.ps1` — nicht im aktuellen
Arbeitsverzeichnis.

### Datendatei

Bei einem Pfad bestimmt die Endung von `-Data` das Format; der Dateiinhalt wird nicht
inspiziert. `-Data` kann aber auch eine rohe JSON-Zeichenkette (Array von Zeilenobjekten
oder ein einzelnes Objekt = eine Zeile) oder direkt ein Objekt sein — dann entfällt die
Datei, und `-EncodingName` hat keine Wirkung:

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

### Mapping

`-Mapping` akzeptiert einen **Pfad zu einer JSON-Datei**, eine **rohe JSON-Zeichenkette**
oder direkt ein **Objekt** (Hashtabelle/PSCustomObject) — in dieser Reihenfolge prüft
FillPDF, ob die Zeichenkette ein vorhandener Pfad ist, sonst ob sie gültiges JSON ist;
anderes ist ein Fehler.

Die Richtung ist festgelegt: **Schlüssel = PDF-Feldname**, **Wert = Spaltenname der
Datendatei** (Kurzform) oder ein Objekt, das beschreibt, woher der Feldwert kommt —
die Spalte darf aus einer CSV-Datei oder aus dem ersten Arbeitsblatt einer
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

#### Feldtypen und erwartete Werte

Welche Werte iText (`SetValue`) pro Feldtyp erwartet — die Basis zum Schreiben von
Mapping-Dateien:

| PDF-Feld | erwarteter Wert | Feldtyp |
|---|---|---|
| Textfeld | beliebiger String (`""` leert das Feld) | `/Tx` |
| Checkbox | On-State-Name ohne Schrägstrich (meist `Yes`), aus = `Off` — in Daten/Mapping: `/Yes`, `/Off` | `/Btn` |
| Radiogruppe | Exportwert des gewünschten Elements, z. B. `Option1`; `Off` löscht die Gruppe | `/Btn` + `/Ff` Bit 16 |
| Pushbutton | nicht über `SetValue` befüllbar | `/Btn` + `/Ff` Bit 17 |
| Combobox | String; ohne Edit-Flag einer der `/Opt`-Werte (Exportwert) | `/Ch` + `/Ff` Bit 18 |
| Listenfeld | wie Combobox; Mehrfachauswahl über `/V` + `/I` | `/Ch` |
| Signaturfeld | nicht über `SetValue` setzbar (nur `PdfSigner`) | `/Sig` |

Gültige Werte pro Feld lassen sich aus der Vorlage auslesen (`GetAppearanceStates()` bei
`/Btn`, `GetOptions()` bei `/Ch`). Details und iText-Hintergründe:
[PDF-Feldtypen und erwartete Werte](docs/pdf-field-types.md).

#### Erweitertes Mapping (ADR 0007)

Jeder Mapping-Wert ist entweder eine Zeichenkette (Spaltenname — Kurzform, wie oben) oder
ein Objekt mit **genau einem** Quellschlüssel und optionalen Modifikatoren:

| Schlüssel | Art | Beispiel | Bedeutung |
|-----------|-----|----------|-----------|
| `column` | Quelle | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | ein Wert der Datenzeile |
| `variable` | Quelle | `{ "variable": "SchoolName" }` | ein Pro-Lauf-Wert aus `-Variables` |
| `env` | Quelle | `{ "env": "DISTRICT" }` | eine Prozess-Umgebungsvariable |
| `value` | Quelle | `{ "value": "Grundschule" }` | ein Literal aus dem Mapping |
| `concat` | Quelle | `{ "concat": ["Vorname", "Nachname"], "separator": " " }` | zusammengesetzter Wert; jedes Element ist eine Zeichenkette (Spalten-Kurzform) oder ein Objekt mit einem der Quellschlüssel `column`/`variable`/`env`/`value` |
| `dateFormat` | Modifikator | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | Format für datumstypisierte Werte (invariante Kultur) — Zeichenketten aus CSV bleiben unverändert |
| `separator` | Modifikator | `{ "concat": [...], "separator": "|" }` | Trennzeichen der `concat`-Teile, Standard ein Leerzeichen (auch `""` möglich) |
| `map` | Modifikator | `{ "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }` | strikte, case-sensitiv exakte Übersetzung des aufgelösten Werts (PDF-Namensnotation für `/Btn`, Exportwerte für `/Ch`); zusammengesetzte Schlüssel über `concat` + `separator`, z. B. `"7a|2"` |

```json
{
  "Schulname":      { "variable": "SchoolName" },
  "Schulbezirk":    { "env": "DISTRICT" },
  "Schulform":      { "value": "Grundschule" },
  "Vorname/n Name": { "concat": ["Vorname", "Nachname"], "separator": " " },
  "Datum":          { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" },
  "Markierfeld 1":  { "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } },
  "Kombinationsfeld 1": { "column": "Auswahl", "map": { "1": "Eintrag1", "2": "Eintrag2", "3": "Eintrag3" } },
  "Note Deutsch":   "D"
}
```

Ablauf pro Eintrag: Teile auflösen → `null` wird zu `''` → datumstypisierte Teile mit
`dateFormat` formatieren, alles andere als Zeichenkette → Teile mit `separator` verbinden →
bei `map` strikte Suche des verbundenen Werts → in das Feld schreiben. Regeln:

- `dateFormat` und `map` auf demselben Eintrag sind unzulässig; unbekannte Schlüssel,
  mehrere Quellschlüssel und leere `concat`-Arrays sind Fehler.
- Ein ungültiges `dateFormat` bricht den Lauf ab, bevor eine PDF geschrieben wird.
- Fehlt eine Quelle (Spalte/Variable/Umgebungsvariable) oder hat der aufgelöste Wert keinen
  `map`-Eintrag, bricht der Lauf mit einer Fehlermeldung ab, die nur die Referenz nennt,
  niemals den Wert.
- Das Mapping ist deklarativ — es wird niemals ausgewertet (kein `"code"`-Schlüssel, kein
  `Invoke-Expression`). Per-Zeile-Logik macht das aufrufende Programm und gibt sie als
  abgeleitetes `-Data`-Objekt oder über `-Variables` weiter.

Die Feldnamen einer Vorlage lassen sich direkt auslesen:

```powershell
. ./functions/Import-iText.ps1
. ./functions/Get-PdfFieldNames.ps1
Import-iText | Out-Null
Get-PdfFieldNames -Path ./test/pdf-templates/test.pdf
```

Für `test/pdf-templates/test.pdf` sind das `Kombinationsfeld 1`, `Markierfeld 1`, `Markierfeld 2`,
`Textfeld 1` und `Textfeld 2`.

## GUI (Proof of Concept)

Für erste Tests mit grafischer Oberfläche gibt es einen PoC auf WPF-Basis — eine dünne Schale um
die CLI, die den Kern unverändert lässt (Design: [ADR 0008](docs/adr/0008-gui-design-and-wpf-poc.md),
Plan: [docs/plans/gui-poc/plan.md](docs/plans/gui-poc/plan.md)):

```powershell
pwsh -STA -File gui\FillPdfGui.ps1
```

- Drag & Drop oder Dateidialog für PDF-Vorlage, Datendatei (`.csv`/`.xlsx`) und Mapping-JSON; die
  AcroForm-Feldnamen der Vorlage lassen sich direkt auslesen und per Auto-Mapping übernehmen.
- Bearbeitbare Datentabelle: Zellen direkt editieren, Zeilen hinzufügen/löschen, TSV aus der
  Zwischenablage (z. B. aus Excel) einfügen. Eine unbearbeitete Datendatei wird 1:1 an `-Data`
  durchgereicht; eine bearbeitete Tabelle wird als temporäre semikolongetrennte CSV übergeben.
- Ausgabeverzeichnis frei wählbar (Standard `out\`); der Lauf geht als pwsh-Kindprozess an
  `FillPdf.ps1`, Protokoll und Exitcode erscheinen in der GUI.
- Ergebnisliste der geschriebenen PDFs mit Öffnen im System-Viewer.

Voraussetzung: Windows mit pwsh 7 und dem Windows-Desktop-Runtime (WPF; auf Windows 11 in-box).
Die GUI lädt iText nie in ihrem eigenen Prozess ([ADR 0004](docs/adr/0004-isolate-fill-run-in-child-process.md)) —
alle PDF-Arbeit läuft in pwsh-Kindprozessen. Der PoC ist nicht Teil des automatisierten Testlaufs;
die manuelle Prüfung auf Windows ist im Plan beschrieben.

## Ablauf eines Laufs

```text
PDF-Vorlage + Datendatei (CSV oder XLSX) + mapping.json → Feldwerte je Zeile → iText füllt das AcroForm → eine PDF je Zeile
```

1. Pflichtparameter prüfen, `-Template` als Datei auflösen.
2. `functions/*.ps1` dot-sourcen und iText über `Import-iText` laden.
3. Mapping über `Resolve-Mapping` normalisieren (Pfad | JSON-Zeichenkette | Objekt); ein
   leeres oder ungültiges Mapping ist ein Fehler, bevor eine PDF geschrieben wird.
4. Feldnamen der Vorlage lesen und das Mapping dagegen prüfen.
5. Ausgabeverzeichnis anlegen und die Daten einlesen: bei einem `-Data`-Pfad anhand der
   Endung (`.csv` über `Import-SemicolonCsv`, `.xlsx` über `Read-ExcelData`), sonst als
   JSON-Zeichenkette/Objekt. `-Variables` ebenso normalisieren.
6. Je Datenzeile die Werte über `ConvertTo-FieldMap` mappen, die PDF schreiben und die
   Zeile auf der Konsole ausgeben.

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
| `template PDF not found: '<pfad>'` | Datei existiert nicht |
| `-Data is neither an existing file nor valid JSON` | `-Data`-Zeichenkette ist weder vorhandener Pfad noch gültiges JSON |
| `-Mapping is neither an existing file nor valid JSON` | `-Mapping`-Zeichenkette ist weder vorhandener Pfad noch gültiges JSON |
| `mapping file has no entries: '<pfad>'` | Mapping-JSON ist leer |
| `unknown key 'x' in mapping entry for field 'y' ...` | Mapping-Eintrag enthält einen unbekannten Schlüssel |
| `mapping entry must contain exactly one source key (column, variable, env, value, concat), field: 'y'` | Mapping-Eintrag hat keinen oder mehrere Quellschlüssel |
| `invalid dateFormat for field 'y': ...` | ungültiges `dateFormat` im Mapping (bricht vor dem ersten PDF ab) |
| `dateFormat and map cannot be combined in one mapping entry, field: 'y'` | `dateFormat` und `map` auf demselben Eintrag |
| `mapping refers to field(s) not present in the PDF: ...` | Feldname im Mapping kommt in der Vorlage nicht vor |
| `no AcroForm fields found in template: '<pfad>'` | Vorlage hat keine Formularfelder |
| `output directory path is a file: '<pfad>'` | `-OutputDir` zeigt auf eine Datei |
| `no data rows found in '<pfad>'` | CSV enthält nur eine Kopfzeile, oder das XLSX-Arbeitsblatt hat nur eine Kopfzeile |
| `Failed importing the Excel workbook '<pfad>' ... No column headers found on top row '1'` | XLSX-Arbeitsblatt ohne Kopfzeile, z. B. eine leere Arbeitsmappe |
| `unsupported data file format: '.xls'; supported formats are .csv and .xlsx` | `-Data`-Pfad endet nicht auf `.csv` oder `.xlsx` |
| `required PowerShell module 'ImportExcel' not found` | XLSX-Lauf ohne installiertes `ImportExcel` |
| `mapped columnName 'x' (for field 'y') not found in data row` | gemappte Spalte fehlt in der Datenzeile |
| `variable 'x' (for field 'y') not found in -Variables` | `-Variables` enthält die Variable nicht |
| `environment variable 'x' (for field 'y') is not set` | Umgebungsvariable ist nicht gesetzt |
| `field 'y': no map entry for the resolved value (source: ...)` | aufgelöster Wert hat keinen `map`-Eintrag |
| `Exception calling ".ctor" ... "PDF header not found."` | Datei unter `-Template` ist keine PDF |

Fehler von iText werden unverändert weitergegeben und erscheinen daher in ihrer .NET-Form. Alle
Meldungen nennen nur Referenzen (Feld-, Spalten-, Variablen-, Umgebungsvariablennamen), niemals
Feldwerte.

## Projektstruktur

| Pfad          | Zweck                                                                                   |
|---------------|-----------------------------------------------------------------------------------------|
| `FillPdf.ps1` | Einstiegspunkt: validiert die Eingaben, lädt `functions/`, schreibt eine PDF je Zeile    |
| `functions/`  | eine Datei je Funktion, siehe unten                                                     |
| `lib/`        | iText 9.8.1.1 samt transitiver Abhängigkeiten — 53 entpackte NuGet-Pakete               |
| `test/`       | Smoke-Test-Harness, Pester-Tests und synthetische Fixtures unter `test/pdf-templates/`, `test/test-data/` und `test/test-mapping/` |
| `gui/`        | GUI-Proof-of-Concept (WPF, [ADR 0008](docs/adr/0008-gui-design-and-wpf-poc.md)): `FillPdfGui.ps1` + `FillPdfGui.xaml` — nicht Teil der CLI-Laufzeit |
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
| `ConvertTo-DateString` | wandelt einen Wert in eine Zeichenkette um; `DateTime`/`DateTimeOffset` mit invariantem Kultur-Format, alles andere mit `[string]`                | Zeichenkette                                      |
| `Resolve-JsonInput`    | gemeinsame Erkennung für `-Mapping`/`-Data`/`-Variables`: Pfad | JSON-Zeichenkette | Objekt                                                             | geparstes Objekt bzw. das Objekt selbst           |
| `Resolve-Mapping`      | normalisiert und validiert das Mapping (Pfad | JSON | Objekt) zu Feld → Eintrag (ADR 0007); prüft `dateFormat` per Probe sofort                | `[ordered]`-Hashtabelle Feld → Eintrag            |
| `ConvertTo-JsonArgument` | serialisiert Objekt-Parameter für den isolierten Kindprozess (inline JSON, bei Überlänge Temp-Datei + Umgebungsvariable)                        | Objekt mit `Text`/`SpillFile`/`EnvVar`            |
| `ConvertTo-FieldMap`   | übersetzt eine Datenzeile über das Mapping in PDF-Feldname → Wert; Einträge als Spalten-Kurzform oder Quell-Objekt (`column`/`variable`/`env`/`value`/`concat` + `dateFormat`/`separator`/`map`), mit `-Variables` | `[ordered]`-Hashtabelle                          |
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
- `test/test-mapping/template_mapping_extended.json` — erweitertes Mapping (Objekt-Einträge mit
  `concat`, `value` und `map`) für `test.pdf` + `test/test-data/data.csv`; Teil des
  Smoke-Harness (als Datei und als JSON-Zeichenkette).

Alle Fixtures sind synthetisch und enthalten keine echten Personendaten.

## Dokumentation

- [ADR 0001](docs/adr/0001-lib-nuget-vendoring-and-import.md) — NuGet-Pakete entpackt in
  `lib/` bündeln und über `Import-iText` laden.
- [ADR 0002](docs/adr/0002-input-size-cap-deferred.md) — Eingabedateien bleiben unbegrenzt; ein
  Opt-in-Parameter ist vorgesehen, falls der Bedarf entsteht.
- [ADR 0003](docs/adr/0003-add-xlsx-import-with-importexcel.md) — XLSX-Eingabe über das Modul
  `ImportExcel`, nur erstes Arbeitsblatt, nur `.xlsx`, CSV bleibt unverändert nutzbar.
- [ADR 0007](docs/adr/0007-extended-mapping-schema.md) — erweitertes Mapping-Schema
  (Quellen `column`/`variable`/`env`/`value`/`concat`, Modifikatoren `dateFormat`/`separator`/`map`)
  und Pfad-|JSON-|Objekt-Eingaben für `-Mapping`/`-Data`/`-Variables`.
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
