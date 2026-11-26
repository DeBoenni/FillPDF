# FillPDF

Ein PowerShell-Modul, das PDF-Formularfelder mit Werten aus einer CSV-Tabelle
füllt (Excel-Unterstützung ist geplant), basierend auf [iText](https://itextpdf.com/).
Pro Datensatz wird ein ausgefülltes PDF erzeugt, wobei alle Formatierungseinstellungen
der einzelnen Formularfelder erhalten bleiben (Schriftart, Größe, Farbe,
Ausrichtung usw.).

> **Status:** Erster Entwurf — das Modul befindet sich in der initialen Entwicklung.
> `FillPDF.ps1` lädt die Funktionen aus `functions/` per Dot-Sourcing, lädt iText
> über `Import-iText` aus `lib/` und schreibt ein ausgefülltes PDF pro Datensatz;
> Excel-Eingabe ist noch geplant.

## Wie es funktioniert

```
CSV-Datei  (Excel-Unterstützung geplant)
      │  ein Datensatz pro Ausgabedokument
      ▼
Feld-Mapping  (Spaltenname  →  PDF-Feldname)
      │
      ▼
iText (AcroForm)  füllt die Felder der PDF-Vorlage
      │  die Felddarstellung bleibt so, wie im PDF definiert
      ▼
Ausgabe: ein ausgefülltes PDF pro Datensatz
```

Weil iText die Werte in die bestehenden AcroForm-Felder schreibt, statt neuen Text
zu zeichnen, bleiben alle in der PDF-Vorlage konfigurierten Formatierungen erhalten.

## Feld-Mapping

Die Spaltennamen der importierten Daten stimmen in der Regel nicht mit den
Feldnamen im PDF-Dokument überein, daher ist ein explizites Mapping erforderlich.
Das Mapping ordnet jedem **PDF-Feldnamen** den **Spaltennamen** in der Datendatei zu.

Das Mapping wird in einer JSON-Datei definiert (z. B. `mapping.json`; vorerst JSON,
andere Formate können folgen):

```json
{
  "FirstName":   "given_name",
  "LastName":    "family_name",
  "Street":      "address_street",
  "Zip":         "address_zip",
  "City":        "address_city",
  "InvoiceDate": "date",
  "Amount":      "total_net"
}
```

Ein gemapptes PDF-Feld, das in der Vorlage nicht existiert, oder eine gemappte
Spalte, die in einem Datensatz fehlt, führt zu einem Fehler und bricht den Lauf ab.
PDF-Felder ohne Mapping-Eintrag bleiben leer; überzählige Spalten in der Datendatei
werden ignoriert.

## Projektstruktur

| Pfad            | Zweck                                                            |
|-----------------|------------------------------------------------------------------|
| `FillPDF.ps1`   | Haupt-Einstiegsskript; lädt die Funktionen per Dot-Sourcing und führt das Ausfüllen aus |
| `functions/`    | Einzelne Funktionsdateien, die von `FillPDF.ps1` verwendet werden |
| `lib/`          | iText und andere Abhängigkeiten (NuGet-Pakete)                   |
| `test/`         | Testskripte sowie Beispiel-PDFs und CSV-/Excel-Dateien           |
| `logs/`         | Laufzeit-Logs (per `.gitignore` ausgeschlossen)                   |
| `docs/`         | ADRs und sonstige Dokumentation                                  |
| `.vibe/`        | Skills, Referenzen und Agenten-Konfigurationen für die Entwicklung |

## Voraussetzungen

- PowerShell 7+
- iText-Assemblies in `lib/`

## Verwendung

```powershell
.\FillPDF.ps1 `
    -Template   .\test\test.pdf `
    -Data       .\test\data.csv `
    -Mapping    .\test\mapping.json `
    -OutputDir  .\out
```

Mit `-NoFlatten` bleibt das AcroForm der Ausgaben bearbeitbar, und
`-EncodingName windows-1252` ist für Datendateien ohne UTF-8-Kodierung gedacht.
Exit-Code 0 bedeutet, dass jeder Datensatz geschrieben wurde; 1 bedeutet ungültige
Eingabe oder ein fehlgeschlagener Datensatz (die Meldung geht an stderr und enthält
niemals Feldwerte).

Für jeden Datensatz in `data.csv` wird ein PDF in `.\out` aus `test.pdf` erstellt,
wobei die gemappten Felder mit den Werten dieses Datensatzes gefüllt werden.

## Entwicklung

- Wiederverwendbare Logik liegt in `functions/` als eine Datei pro Funktion;
  `FillPDF.ps1` lädt sie per Dot-Sourcing.
- Testdaten (PDF-Vorlagen, CSV-/Excel-Beispiele, erwartete Ausgaben) liegen in
  `test/`.
- Laufzeit-Logs werden nach `logs/` geschrieben (bereits durch `.gitignore` abgedeckt).
