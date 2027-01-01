# Mapping erstellen — `mapping.json` und PowerShell-Objekte

<p align="center">
  <a href="../mapping.md">English</a> | <a href="mapping.md">Deutsch</a>
</p>

Das Mapping beschreibt pro PDF-Feld, woher sein Wert kommt: aus einer Spalte der
Datendatei, aus `-Variables`, aus einer Umgebungsvariable, als Literal, zusammengesetzt
aus mehreren Teilen (`concat`) oder als Zeilenzähler (`counter`). Diese Anleitung zeigt
anhand von Beispielen, wie ein Mapping aufgebaut ist und in welchen Formen `-Mapping`,
`-Data` und `-Variables` übergeben werden können, und listet die Regeln und Constraints,
die beim Erstellen gelten.

Schema-Entscheidungen: [ADR 0007](../adr/0007-extended-mapping-schema.md) (erweiterte Einträge
und Objekteingaben), [ADR 0009](../adr/0009-output-file-name-template.md) (reservierter
Schlüssel `_fileName` + `counter`). Überblick über alle Parameter: README, Abschnitt
„Verwendung“ und „Mapping“. Fertige Beispiele liegen unter `test/test-mapping/`.

## Grundidee

- Die Richtung ist festgelegt: **Schlüssel = PDF-Feldname**, **Wert = Quelle des Feldwerts**.
- `-Mapping`, `-Data` und `-Variables` akzeptieren jeweils dieselben drei Eingabeformen.
  Die Erkennung prüft in dieser Reihenfolge: 1) **Pfad** zu einer JSON-Datei (die
  Zeichenkette ist ein vorhandener Dateipfad), 2) **rohe JSON-Zeichenkette**, 3) **Objekt**
  (Hashtabelle/PSCustomObject/Array — wird unverändert durchgereicht). Eine Zeichenkette,
  die weder vorhandener Pfad noch gültiges JSON ist, ist ein sauberer Fehler
  (`-Mapping is neither an existing file nor valid JSON`), der den Inhalt nicht nennt.
- Das Mapping wird einmal pro Lauf über `Resolve-Mapping` normalisiert und validiert —
  ungültige Einträge (unbekannte Schlüssel, mehrere Quellschlüssel, ungültiges
  `dateFormat`, leeres `concat`, …) brechen den Lauf ab, **bevor die erste PDF geschrieben
  wird**. Danach werden die Feldnamen gegen die Vorlage geprüft (`Get-PdfFieldNames`);
  unbekannte Felder sind ebenfalls ein Fehler vor dem ersten Schreiben.
- Das Mapping ist **deklarativ** — es wird niemals ausgewertet (kein `"code"`-Schlüssel,
  kein `Invoke-Expression`). Per-Zeile-Logik macht das aufrufende Programm und gibt sie als
  abgeleitetes `-Data`-Objekt oder über `-Variables` weiter.

## Schritt für Schritt: das erste Mapping

1. Feldnamen der Vorlage auslesen:
   ```powershell
   . ./functions/Import-iText.ps1
   . ./functions/Get-PdfFieldNames.ps1
   Import-iText | Out-Null
   Get-PdfFieldNames -Path ./test/pdf-templates/test.pdf
   # Kombinationsfeld 1, Markierfeld 1, Markierfeld 2, Textfeld 1, Textfeld 2
   ```

2. Spaltennamen der Datenquelle notieren — CSV: Kopfzeile (erste nicht leere Zeile, z. B.
   `LangerText;MarkierungHier;MarkierungDa;ComicText;Auswahl` in
   `test/test-data/data.csv`); XLSX: erste Zeile des ersten Arbeitsblatts.

3. Mapping schreiben — für einfache Fälle genügt die Kurzform (Zeichenkette = Spaltenname),
   siehe `test/test-mapping/mapping.json`:

   ```json
   {
       "Textfeld 1": "LangerText",
       "Markierfeld 1": "MarkierungHier",
       "Markierfeld 2": "MarkierungDa",
       "Textfeld 2": "ComicText",
       "Kombinationsfeld 1": "Auswahl"
   }
   ```

4. Lauf starten:

   ```powershell
   pwsh -File FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data test/test-data/data.csv `
       -Mapping test/test-mapping/mapping.json -OutputDir out
   # schreibt out/test_filled_1.pdf, Exitcode 0
   ```

Die Regeln dazu — jedes gemappte Feld muss in der Vorlage existieren, fehlende Spalten
brechen ab, nicht gemappte Felder bleiben leer, leere Zellen werden zu `''` — sind im
Abschnitt [Constraints und Validierungsregeln](#constraints-und-validierungsregeln)
gesammelt.

## Mapping und Daten als PowerShell-Objekte

Statt über Dateien können `-Mapping`, `-Data` und `-Variables` direkt als Objekte übergeben
werden — praktisch, wenn das aufrufende Skript die Werte bereits im Speicher hat.
**Objekt-Eingaben funktionieren, wenn `FillPdf.ps1` im selben Prozess aufgerufen wird**
(ADR 0006: In-Process-Ausführung), also z. B. per `& ./FillPdf.ps1 …` aus einem aufrufenden
Skript oder einer interaktiven Session. Über die Kommandozeile eines *neuen* Prozesses
(`pwsh -File …`) lassen sich Objekte nicht übergeben — dort eine JSON-Zeichenkette
(`-Mapping ($mapping | ConvertTo-Json -Depth 10 -Compress)`) oder einen Dateipfad verwenden.
Dieses
Beispiel läuft gegen `test/pdf-templates/test.pdf` und erzeugt `out/Mustermann_Max-001.pdf`
und `out/Mustermann_Erika-002.pdf` (vgl. `test/test-mapping/mapping_filename.json`):

```powershell
$rows = @(
    [pscustomobject]@{ Nachname = 'Mustermann'; Vorname = 'Max' }
    [pscustomobject]@{ Nachname = 'Mustermann'; Vorname = 'Erika' }
)

$mapping = [ordered]@{
    '_fileName'  = @{
        concat    = @('Nachname', @{ value = '_' }, 'Vorname', @{ value = '-' },
                       @{ counter = @{ start = 1; pad = 3 } })
        separator = ''
    }
    'Textfeld 1' = 'Nachname'
    'Textfeld 2' = 'Vorname'
}

& ./FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data $rows -Mapping $mapping -OutputDir out
```

Ein zweites Beispiel mit `-Variables`, `concat`, `dateFormat` und `map` (wieder gegen
`test/pdf-templates/test.pdf`):

```powershell
$rows = @(
    [pscustomobject]@{
        LangerText = 'Ada'; ComicText = 'Lovelace'
        AusgDatum = [datetime]'2026-11-27'
        MarkierungHier = 'ja'
        Auswahl = '2'
    }
)

$mapping = [ordered]@{
    'Textfeld 1'         = @{ concat = @('LangerText', 'ComicText'); separator = ' ' }
    'Textfeld 2'         = @{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' }
    'Markierfeld 1'      = @{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } }
    'Markierfeld 2'      = @{ variable = 'Mark2' }
    'Kombinationsfeld 1' = @{ column = 'Auswahl'; map = @{ '1' = 'Eintrag1'; '2' = 'Eintrag2'; '3' = 'Eintrag3' } }
}

& ./FillPdf.ps1 -Template test/pdf-templates/test.pdf -Data $rows -Mapping $mapping `
    -Variables @{ Mark2 = '/Off' } -OutputDir out -NoFlatten
# liest sich zurueck als: Textfeld 1 = 'Ada Lovelace', Textfeld 2 = '27.11.2026',
# Markierfeld 1 = 'Yes', Markierfeld 2 = 'Off', Kombinationsfeld 1 = 'Eintrag2'
```

Hinweise zu Objekteingaben:

- **Feldnamen exakt übernehmen**: `Get-PdfFieldNames` liefert die Namen so, wie die Vorlage
  sie meldet. Hashtabellen-Schlüssel sind in PowerShell case-insensitiv — nimm die
  Schreibweise aus der Vorlage 1:1, damit Mapping und Feld sicher zusammenpassen.
- `-Data` als Objekt: ein Array von Zeilenobjekten oder ein einzelnes Objekt (= genau eine
  Zeile); Hashtabellen-Zeilen werden intern zu `[pscustomobject]` gecastet. Ein leeres Array
  (`@()` bzw. `'[]'` als JSON) schreibt 0 PDFs („Done: 0“); bei CSV-/XLSX-Dateien ist eine
  leere Zeilenmenge dagegen ein Fehler.
- JSON-Zeichenketten-Eingaben: ISO-Datumsstrings werden beim Parsen wieder zu `DateTime`
  re-hydratisiert — `dateFormat` greift also auch bei JSON-String-Eingaben.
- `-EncodingName` wirkt nur bei CSV-Dateipfaden; bei XLSX und Objekteingaben hat der
  Parameter keine Wirkung.
- `-Variables` als Objekt, JSON-Zeichenkette oder Pfad: pro-Lauf-Werte für Einträge mit der
  Quelle `{ "variable": "…" }`.

## Erweiterte Einträge (ADR 0007)

Jeder Mapping-Wert ist entweder eine Zeichenkette (Spaltenname — Kurzform,
rückwärtskompatibel) oder ein Objekt mit **genau einem** Quellschlüssel und optionalen
Modifikatoren:

| Schlüssel | Art | JSON | PowerShell | Bedeutung |
|-----------|-----|------|------------|-----------|
| `column` | Quelle | `{ "column": "AusgDatum" }` | `@{ column = 'AusgDatum' }` | ein Wert der Datenzeile |
| `variable` | Quelle | `{ "variable": "SchoolName" }` | `@{ variable = 'SchoolName' }` | ein Pro-Lauf-Wert aus `-Variables` |
| `env` | Quelle | `{ "env": "DISTRICT" }` | `@{ env = 'DISTRICT' }` | eine Prozess-Umgebungsvariable |
| `value` | Quelle | `{ "value": "Grundschule" }` | `@{ value = 'Grundschule' }` | ein Literal aus dem Mapping |
| `concat` | Quelle | `{ "concat": ["Vorname", "Nachname"], "separator": " " }` | `@{ concat = @('Vorname', 'Nachname'); separator = ' ' }` | zusammengesetzter Wert; jedes Element ist eine Zeichenkette (Spalten-Kurzform) oder ein Objekt mit genau einem der Quellschlüssel `column`/`variable`/`env`/`value`/`counter` (kein verschachteltes `concat`) |
| `counter` | Quelle | `{ "counter": { "start": 1, "pad": 3 } }` | `@{ counter = @{ start = 1; pad = 3 } }` | Zeilenzähler — Details siehe nächster Abschnitt |
| `dateFormat` | Modifikator | `{ "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" }` | `@{ column = 'AusgDatum'; dateFormat = 'dd.MM.yyyy' }` | Format für datumstypisierte Werte (invariante Kultur) — Zeichenketten aus CSV bleiben unverändert |
| `separator` | Modifikator | `{ "concat": […], "separator": "\|" }` | `@{ concat = …; separator = '\|' }` | Trennzeichen der `concat`-Teile, Standard ein Leerzeichen (auch `""` möglich) |
| `map` | Modifikator | `{ "column": "MarkierungHier", "map": { "ja": "/Yes", "nein": "/Off" } }` | `@{ column = 'MarkierungHier'; map = @{ ja = '/Yes'; nein = '/Off' } }` | strikte, case-sensitiv exakte Übersetzung des aufgelösten Werts (PDF-Namensnotation für `/Btn`, Exportwerte für `/Ch`); zusammengesetzte Schlüssel über `concat` + `separator`, z. B. `"7a\|2"` |

JSON-Beispiel (Auszug aus `test/test-mapping/template_mapping_extended.json`):

```json
{
    "Vorname/n Name": { "concat": ["Vorname", "Name"], "separator": " " },
    "Datum":          { "column": "AusgDatum", "dateFormat": "dd.MM.yyyy" },
    "Arbeits- und Sozialverhalten": {
        "column": "AuSAnl",
        "map": { "ja": "ja", "nein": "nein" }
    }
}
```

Ablauf pro Eintrag (in `ConvertTo-FieldMap`): Teile auflösen → `null` wird zu `''` →
datumstypisierte Teile mit `dateFormat` formatieren (invariante Kultur), alles andere als
`[string]` → Teile mit `separator` verbinden → bei `map` strikte Suche des verbundenen
Werts (Treffer oder Fehler) → in das Feld schreiben.

## Eigene Ausgabedateinamen: reservierter Schlüssel `_fileName` und `counter` (ADR 0009)

Ohne `_fileName` heißt die Ausgabe wie bisher `<Vorlagenname>_filled_<Zeilennummer>.pdf`
(Zeilen ab 1, ohne Kopfzeile/Leerzeilen). Mit dem reservierten Top-Level-Schlüssel
`_fileName` legt das Mapping den Namen jeder Ausgabedatei pro Zeile fest. Sein Wert ist ein
**normaler Eintrag** (Kurzform oder Objekt) und wird vor der Feldvalidierung aus dem
Mapping herausgenommen — er wird nie gegen die AcroForm-Felder der Vorlage geprüft.
Beispiel (`test/test-mapping/mapping_filename.json`):

```json
{
    "_fileName": {
        "concat": [
            { "column": "Nachname" },
            { "value": "_" },
            { "column": "Vorname" },
            { "value": "-" },
            { "counter": { "start": 1, "pad": 3 } }
        ],
        "separator": ""
    },
    "Textfeld 1": "Nachname",
    "Textfeld 2": "Vorname"
}
```

ergibt `Mustermann_Max-001.pdf`, `Mustermann_Erika-002.pdf`, … Alle `_fileName`-Teile
(column, value, counter) gehen durch dieselbe Eintrags-Pipeline wie Feldwerte — `concat`,
`separator`, `dateFormat` und `map` funktionieren in Dateinamen genauso.

**`counter`** ist in jedem Eintrag zulässig (Feldwerte und `_fileName`, auch als
`concat`-Element). Wert: eine Ganzzahl (`"counter": 5` → Start bei 5) oder ein Objekt
`{ "start": <int>, "pad": <int> }` (Standard `start = 1`, `pad = 0`; unbekannte Schlüssel
werden abgelehnt, `pad` muss `>= 0` sein). Aufgelöster Wert = `start + Zeilennummer − 1`
(`FillPdf.ps1` übergibt die 1-basierte Zeilennummer), bei `pad > 0` nullstellig auf `pad`
Ziffern aufgefüllt (`001`). Ohne `start` beginnt der Zähler also bei 1 und verhält sich wie
die bisherige Zeilennummerierung.

**Sicherheitsregeln für den aufgelösten Namen** — der Name stammt aus Datenzellen und ist
damit nicht vertrauenswürdig; vor jedem Schreiben wird er über `ConvertTo-SafeOutputPath`
behandelt:

1. Sanitizing auf **ein einziges Pfadsegment** direkt unter `-OutputDir` (keine
   Unterverzeichnisse): führende/nachfolgende Leerzeichen und Punkte werden abgeschnitten;
   beim Zerlegen an `/` und `\` wird ein Segment `..` zu `_`; jedes Zeichen aus der
   festen Windows-Menge ungueltiger Dateinamen-Zeichen (Steuerzeichen 0-31 sowie
   `: \ / * ? " < > \|`) wird zu `_` ersetzt — bewusst plattformunabhaengig (nicht
   `[System.IO.Path]::GetInvalidFileNameChars()`, das unter Linux nur `\0` und `/`
   enthaelt), damit ein auf einem beliebigen OS bereinigter Name auch unter
   Windows sicher ist.
2. Reservierte Windows-Gerätenamen (`CON`, `PRN`, `AUX`, `NUL`, `COM1-9`, `LPT1-9` — auch
   mit Endung, z. B. `CON.pdf`) erhalten ein angehängtes `_`.
3. Leeres Ergebnis → Fehler.
4. Namensteil länger als 200 Zeichen → Fehler (kein Abschneiden; das könnte kollidieren).
5. Endungs-Normalisierung: eine nachgestellte Endung `.pdf` (egal welche Groß-/Kleinschreibung)
   wird entfernt, dann wird immer genau einmal `.pdf` angehängt.
6. Containment (Defense in Depth, z. B. gegen NTFS-Alternate-Data-Streams): Der Pfad wird
   unter das aufgelöste `-OutputDir` gejoint, absolut gemacht und per `GetRelativePath`
   geprüft; ein Pfad, der das Ausgabeverzeichnis verlässt, wird abgelehnt.

**Kollision und Mehrdeutigkeit**: Lösen zwei Zeilen desselben Laufs denselben Ausgabepfad
auf, bricht der Lauf mit Exitcode 1 ab (`row <n>: output file name collision …`) — innerhalb
eines Laufs wird nie überschrieben; Dateien früherer Läufe werden wie bisher überschrieben.
Ein `counter` im `_fileName` macht die Namen eindeutig. Hat die Vorlage zugleich ein Feld,
das wörtlich `_fileName` heißt, und nutzt das Mapping den reservierten Schlüssel, ist das
ein Fehler (`ambiguous mapping key '_fileName' …`). Fehlermeldungen nennen nur die
Zeilennummer, niemals den aufgelösten Namen (der PII enthalten kann); die Erfolgszeile auf
der Konsole gibt den Ausgabepfad dagegen aus.

## Constraints und Validierungsregeln

Diese Regeln werden bei `Resolve-Mapping` bzw. `ConvertTo-FieldMap` durchgesetzt. Alle
Mapping-Strukturfehler feuern **vor der ersten geschriebenen PDF**, Quellenfehler
(Spalte/Variable/Umgebung fehlt, `map`-Treffer fehlt) feuern beim Auflösen der betroffenen
Zeile. Fehlermeldungen nennen nur Referenzen (Feld-, Spalten-, Variablen-, Umgebungs-
variablennamen, Zeilennummer), niemals aufgelöste Werte. Die exakten Meldungstexte stehen
in der Referenztabelle [README — Fehlerfälle](../../READMEs/README.de.md#fehlerfälle).

- Das Mapping muss ein nicht-leeres Objekt sein (PDF-Feldname → Eintrag); ein leeres Mapping
  ist ein Fehler.
- Jeder Eintrag ist eine Zeichenkette (Spalten-Kurzform) oder ein Objekt; alles andere ist ein
  Fehler.
- Ein Objekt-Eintrag enthält **genau einen** Quellschlüssel (`column`, `variable`, `env`,
  `value`, `concat`, `counter`) — null oder mehrere sind ein Fehler. Unbekannte Schlüssel
  (auch in `concat`-Elementen) werden abgelehnt.
- `column`/`variable`/`env` müssen nicht-leere Zeichenketten sein; `concat` muss ein
  nicht-leeres Array sein, dessen Elemente Zeichenketten oder Objekte mit genau einem der
  Quellschlüssel `column`/`variable`/`env`/`value`/`counter` sind.
- `counter` ist eine Ganzzahl oder ein Objekt mit Teilmenge von `start`/`pad` (beide
  Ganzzahlen, `pad >= 0`).
- `dateFormat` und `map` auf demselben Eintrag sind unzulässig. `dateFormat` muss eine
  nicht-leere Zeichenkette sein und wird per Probe sofort validiert — ein ungültiges Format
  bricht vor dem ersten PDF ab. `dateFormat` wirkt nur auf datumstypisierte Werte
  (`DateTime`/`DateTimeOffset`, z. B. XLSX-Datumzellen oder re-hydratisierte JSON-Daten);
  Zeichenketten aus CSV bleiben unverändert.
- `separator` muss eine Zeichenkette sein (Standard: ein Leerzeichen, auch `""`).
- `map` muss ein Objekt sein; die Suche ist strikt und case-sensitiv (Ordinal). Hat der
  aufgelöste Wert keinen `map`-Eintrag, bricht der Lauf ab.
- Fehlt eine gemappte Quelle (Spalte/Variable/Umgebungsvariable), bricht der Lauf beim
  Auflösen der betroffenen Zeile ab.
- `counter` benötigt die Zeilennummer (`-RowIndex`); `FillPdf.ps1` übergibt sie immer. Wird
  `ConvertTo-FieldMap` direkt ohne `-RowIndex` mit einem `counter`-Eintrag aufgerufen, wirft
  die Quelle einen Fehler, der das Feld nennt.
- Der reservierte Schlüssel `_fileName` wird vor der Feldvalidierung extrahiert; ohne
  `-FileNameSpec`-Out-Parameter (intern) ist `_fileName` ein Fehler. Siehe Abschnitt oben zu
  Sanitizing, Kollision und Mehrdeutigkeit.
- Feldnamen im Mapping müssen in der Vorlage existieren; Felder ohne Mapping-Eintrag
  bleiben leer.
- Checkbox-/Radiofelder erwarten PDF-Namensnotation (`/Yes`, `/Off`); bei `/Btn`-Feldern
  entfernt `Set-PdfFormFields` den führenden Schrägstrich. Welche Werte pro Feldtyp erwartet
  werden: [PDF-Feldtypen und erwartete Werte](pdf-field-types.md).
- Das Mapping wird nie ausgewertet: kein `"code"`-Schlüssel, kein `Invoke-Expression` —
  unbekannte Schlüssel sind ohnehin ein Validierungsfehler.
## Siehe auch

- [ADR 0007 — erweitertes Mapping-Schema](../adr/0007-extended-mapping-schema.md)
- [ADR 0009 — eigene Ausgabedateinamen über `_fileName` + `counter`](../adr/0009-output-file-name-template.md)
- README: Abschnitte „Verwendung“, „Mapping“, „Ausgabe“, „Fehlerfälle“
- [PDF-Feldtypen und die von iText erwarteten Werte](pdf-field-types.md)
- Fertige Mapping-Beispiele: `test/test-mapping/` (`mapping.json`,
  `template_mapping_extended.json`, `mapping_filename.json`)
- Funktions-Referenz (comment-based help): `functions/Resolve-Mapping.ps1`,
  `functions/ConvertTo-FieldMap.ps1`, `functions/ConvertTo-SafeOutputPath.ps1`,
  `functions/Resolve-JsonInput.ps1`
