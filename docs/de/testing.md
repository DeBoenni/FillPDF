# Tests und Pester

<p align="center">
  <a href="../testing.md">English</a> | <a href="testing.md">Deutsch</a>
</p>

Diese Dokumentation beschreibt die Teststrategie von FillPDF, die Ausführung der automatisierten Tests und die Konventionen für neue Tests.

FillPDF verwendet zwei sich ergänzende Testebenen:

1. **Pester-Tests** unter `test/*.Tests.ps1` prüfen Funktionen, Integrationspunkte, Fehlerfälle und Regressionen.
2. Der **Smoke-Test** `test/test_FillPDF.ps1` startet den tatsächlichen Einstiegspunkt `FillPdf.ps1` als separaten PowerShell-Prozess und prüft den vollständigen CLI-Ablauf.

Für Änderungen am Verhalten von FillPDF müssen grundsätzlich beide Testebenen erfolgreich durchlaufen werden.

## Voraussetzungen

### PowerShell

Für FillPDF und alle Tests wird PowerShell 7 oder neuer benötigt:

```powershell
pwsh --version
```

Alle Pester-Testdateien beginnen mit:

```powershell
#Requires -Version 7.0
```

Die Tests sollten deshalb mit `pwsh` und nicht mit Windows PowerShell 5.1 ausgeführt werden.

### Pester

Für die automatisierten Tests wird Pester 5 benötigt.
Pester 6 wird derzeit nicht unterstützt. Die Tests verwenden die Pester-5-Assertion-Syntax (Should -Be, Should -Throw, Should -Contain usw.), die nicht mit der geänderten Assertion-Syntax von Pester 6 kompatibel ist.

Ein nacktes `Invoke-Pester` lädt die neueste installierte Pester-Version (falls vorhanden 6.x) — deshalb vor jedem Lauf die Version festlegen (`Import-Module Pester -RequiredVersion 5.7.1`, siehe unten) oder direkt den Frischer-Prozess-One-Liner aus dem Hinweis in „Gesamte Pester-Suite" verwenden.

Installierte Versionen anzeigen:

```powershell
Get-Module -ListAvailable Pester |
    Sort-Object Version -Descending
```

Pester bei Bedarf für den aktuellen Benutzer installieren:

```powershell
Install-Module Pester -Scope CurrentUser
```

Falls mehrere Versionen installiert sind, kann vor dem Testlauf gezielt eine geeignete Version importiert werden:

```powershell
Import-Module Pester -RequiredVersion 5.7.1
```

### ImportExcel

Tests, die XLSX-Dateien erzeugen oder verarbeiten, benötigen zusätzlich das Modul `ImportExcel`. Das gilt insbesondere für `Read-ExcelData.Tests.ps1` und für zukünftige XLSX-Tests.

Installierte Versionen anzeigen:

```powershell
Get-Module -ListAvailable ImportExcel |
    Sort-Object Version -Descending
```

Modul bei Bedarf installieren:

```powershell
Install-Module ImportExcel -Scope CurrentUser
```

Fehlt `ImportExcel`, werden die betroffenen XLSX-Tests nicht automatisch übersprungen, sondern schlagen fehl. CSV-Tests und reine PDF-Tests benötigen das Modul nicht.

### iText

Die Tests verwenden die realen iText-Assemblies aus `lib/`. Ein Paket-Restore oder Netzwerkzugriff während des Testlaufs ist nicht erforderlich.

`Import-iText` muss ausgeführt worden sein, bevor ein Test iText-Typen verwendet. Die Funktion ist idempotent und kann daher mehrfach aufgerufen werden.

## Tests ausführen

Die folgenden Befehle werden aus dem Stammverzeichnis des Repositorys ausgeführt.

### Gesamte Pester-Suite

```powershell
Invoke-Pester -Path ./test
```

Für eine ausführliche Ausgabe:

```powershell
Invoke-Pester -Path ./test -Output Detailed
```

**Hinweis:** Die Suite pro Lauf in einem frischen pwsh-Prozess ausführen (One-Liner unten). Auf den unterstützten Laufzeiten — pwsh 7.6 LTS (.NET 10) und pwsh 7.7.1+ (.NET 11.0.1+), ADR 0012 — sind wiederholte In-Process-Läufe verifiziert sicher (Experiment 2026-12-15: 3 aufeinanderfolgende `Invoke-Pester`-Durchläufe in einem pwsh-7.7.1-Prozess, alle grün); ein frischer Prozess pro Lauf bleibt die empfohlene Isolation. Der alte Warnhinweis galt für .NET 11.0.0 (pwsh 7.7.0), das inzwischen beim Start abgelehnt wird: Dort kann ein langlebiger Prozess prozessweit mit `NullReferenceException` in `SetValue` ausfallen (siehe `docs/analyses/ERROR_setvalue-nre/` und ADR 0006). Frischer Prozess pro Lauf:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"
```

Pester sucht unter `test/` nach Dateien mit dem Namensschema:

```text
*.Tests.ps1
```

Ein erfolgreicher Lauf endet ohne fehlgeschlagene Tests.

### Vibe-Konfigurationstests (`Vibe-Config.Tests.ps1`)

`test/Vibe-Config.Tests.ps1` prüft nicht den Produktivcode, sondern die Vibe-Konfiguration des
Projekts: die Agenten-Profile unter `.vibe/agents/` (TOML vorhanden, `agent_type = "subagent"`,
Verweis auf die Persona-`.md`, report-only-Personas ohne Schreibrechte), die Deklarationen in
`.vibe/hooks.toml` (Hook-Kommandos verweisen auf existierende Skripte) und das Verhalten der
Hook-Skripte (z. B. die Deny/Allow-Matrix des Shell-Guards) anhand von Beispiel-Payloads. Dafür
werden nur PowerShell-Bordmittel benötigt.

Das `.vibe/`-Verzeichnis ist für die Produktivtests optional. Fehlt es (z. B. in einem Export des
Repos ohne KI-Setup), registriert `Vibe-Config.Tests.ps1` zur Discovery-Zeit keine Tests — der Lauf
bleibt grün. Wer `.vibe/` hat, die Konfigurationstests aber gezielt überspringen möchte:

```powershell
Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1'
```

bzw. im frischen Prozess:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1' -Output Detailed"
```

### Einzelne Testdatei

Während der Entwicklung kann eine einzelne Testdatei ausgeführt werden:

```powershell
Invoke-Pester `
    -Path ./test/Set-PdfFormFields.Tests.ps1 `
    -Output Detailed
```

PowerShell verwendet für Zeilenfortsetzungen normalerweise den Backtick. Die plattformunabhängig eindeutigere Schreibweise ist eine Parameter-Hashtabelle:

```powershell
$config = @{
    Path   = './test/Set-PdfFormFields.Tests.ps1'
    Output = 'Detailed'
}

Invoke-Pester @config
```

### Einzelnen Test auswählen

Ein bestimmter `It`-Block kann über seinen Namen ausgewählt werden:

```powershell
Invoke-Pester `
    -Path ./test `
    -TestName 'loads assemblies'
```

Alternativ:

```powershell
$config = @{
    Path     = './test'
    TestName = 'loads assemblies'
    Output   = 'Detailed'
}

Invoke-Pester @config
```

Der Testname muss dem Namen des betreffenden `It`-Blocks entsprechen. Ein fokussierter Testlauf verkürzt den Entwicklungszyklus, ersetzt vor dem Abschluss einer Änderung aber nicht die vollständige Testsuite.

### Smoke-Test

Der Smoke-Test wird separat ausgeführt:

```powershell
pwsh -File test/test_FillPDF.ps1
```

`test/test_FillPDF.ps1` ist ein eigenständiges PowerShell-Testskript und kein Pester-Test. Es startet `FillPdf.ps1` als Kindprozess und prüft das Verhalten aus Sicht eines tatsächlichen CLI-Aufrufers.

Der Smoke-Test prüft insbesondere:

- erfolgreiche Aufrufe mit Exitcode `0`,
- definierte Fehlerpfade mit Exitcode `1`,
- eine erzeugte PDF je Datenzeile,
- die erwartete Benennung der Ausgabedateien,
- zurückgelesene Werte in den erzeugten PDF-Dateien,
- die Standardausgabe mit geglättetem AcroForm,
- die Ausgabe mit `-NoFlatten`,
- die Unverändertheit der Eingabevorlage.

Die grundlegende Smoke-Test-Kombination besteht aus:

```text
test/pdf-templates/test.pdf
test/test-data/data.csv
test/test-mapping/mapping.json
```

### Vollständige Verifikation

Vor einem Commit oder dem Abschluss einer Verhaltensänderung sind beide Testläufe auszuführen:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"
pwsh -File test/test_FillPDF.ps1
```

Eine Änderung gilt nicht als vollständig geprüft, wenn lediglich ein einzelner, direkt betroffener Test erfolgreich ist.

## Teststruktur

Die Tests und Testdaten liegen unter `test/`:

```text
test/
├── *.Tests.ps1
├── test_FillPDF.ps1
├── pdf-templates/
├── test-data/
└── test-mapping/
```

| Bereich | Zweck |
|---|---|
| `*.Tests.ps1` | Pester-Tests für Funktionen, Integrationspunkte und Regressionen |
| `Vibe-Config.Tests.ps1` | Konfigurationstests für `.vibe/` (Agenten-Profile, Hooks); optional, siehe „Vibe-Konfigurationstests“ |
| `test_FillPDF.ps1` | Smoke-Test des vollständigen CLI-Ablaufs |
| `pdf-templates/` | synthetische PDF-Vorlagen |
| `test-data/` | synthetische CSV- und XLSX-Testdaten |
| `test-mapping/` | Mapping-Dateien für die Test-Fixtures |

Die Verzeichnisse enthalten neben den grundlegenden Smoke-Test-Fixtures weitere Dateien für spezielle Szenarien, beispielsweise XLSX-Verarbeitung, erweitertes Mapping und Choice-Field-Appearances.

Eine vollständige Liste einzelner Fixtures wird hier bewusst nicht gepflegt. Die Verzeichnisstruktur und die jeweiligen Tests sind die maßgebliche Referenz, damit diese Dokumentation bei neuen Fixtures nicht unnötig veraltet.

## Pfade und Fixtures

Testdateien lösen ihre Fixtures relativ zu `$PSScriptRoot` auf. Dadurch funktionieren sie unabhängig vom aktuellen Arbeitsverzeichnis des Aufrufers.

Beispiel:

```powershell
$templatePath = Join-Path `
    $PSScriptRoot `
    'pdf-templates' `
    'test.pdf'
```

Alternativ ohne Zeilenfortsetzung:

```powershell
$templatePath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
```

Tests dürfen nicht darauf angewiesen sein, dass sie aus einem bestimmten Verzeichnis gestartet werden. Sie dürfen außerdem keine produktiven Dateien, externen Freigaben oder echten personenbezogenen Daten voraussetzen.

## Temporäre Dateien

Automatisierte Tests schreiben ihre Ausgaben nicht nach `out/`. Stattdessen erhält jeder Test ein eigenes temporäres Verzeichnis.

```powershell
BeforeEach {
    $script:outputDirectory = Join-Path `
        ([System.IO.Path]::GetTempPath()) `
        "fillpdf-test-$([guid]::NewGuid())"

    New-Item `
        -ItemType Directory `
        -Path $script:outputDirectory |
        Out-Null
}

AfterEach {
    Remove-Item `
        -LiteralPath $script:outputDirectory `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue
}
```

Diese Isolation verhindert, dass:

- Tests die regulären Ausgaben unter `out/` verändern,
- Ausgaben eines Tests einen anderen Test beeinflussen,
- alte Dateien einen Test fälschlicherweise erfolgreich erscheinen lassen,
- parallele oder wiederholte Testläufe denselben Ausgabepfad verwenden.

Die Aufräumlogik gehört in `AfterEach` oder `AfterAll`, damit sie auch bei fehlgeschlagenen Assertions ausgeführt wird.

## Aufbau einer Pester-Testdatei

Eine neue Testdatei wird unter folgendem Namen abgelegt:

```text
test/<Komponente>.Tests.ps1
```

Beispiel:

```text
test/Set-PdfFormFields.Tests.ps1
```

Grundstruktur:

```powershell
#Requires -Version 7.0

BeforeAll {
    . (Join-Path `
        $PSScriptRoot `
        '..' `
        'functions' `
        'Import-iText.ps1')

    . (Join-Path `
        $PSScriptRoot `
        '..' `
        'functions' `
        'Set-PdfFormFields.ps1')

    Import-iText | Out-Null

    $script:templatePath = Join-Path `
        $PSScriptRoot `
        'pdf-templates' `
        'test.pdf'
}

Describe 'Set-PdfFormFields' {
    BeforeEach {
        $script:outputDirectory = Join-Path `
            ([System.IO.Path]::GetTempPath()) `
            "fillpdf-test-$([guid]::NewGuid())"

        New-Item `
            -ItemType Directory `
            -Path $script:outputDirectory |
            Out-Null
    }

    AfterEach {
        Remove-Item `
            -LiteralPath $script:outputDirectory `
            -Recurse `
            -Force `
            -ErrorAction SilentlyContinue
    }

    It 'throws when a mapped field does not exist in the PDF' {
        # Arrange
        $outputPath = Join-Path $script:outputDirectory 'invalid.pdf'

        # Act und Assert
        {
            Set-PdfFormFields `
                -Path $script:templatePath `
                -Data @{ 'NoSuchField' = 'x' } `
                -OutputPath $outputPath
        } | Should -Throw -ExpectedMessage '*not found in PDF*'
    }
}
```

Das Beispiel verwendet absichtlich keine Hilfsfunktion aus `test/test_FillPDF.ps1`. Hilfsfunktionen des Smoke-Harness stehen in einer separaten Pester-Testdatei nicht automatisch zur Verfügung.

Wenn eine Pester-Testdatei eine Read-back-Hilfsfunktion benötigt, muss diese in der Testdatei definiert, über eine gemeinsame Test-Helper-Datei eingebunden oder durch eine vorhandene öffentliche Funktion ersetzt werden.

## Arrange, Act und Assert

Tests sollen nach dem Muster **Arrange → Act → Assert** aufgebaut sein.

### Arrange

Der Test stellt alle benötigten Voraussetzungen her:

- Funktionen laden,
- iText initialisieren,
- Fixture-Pfade bestimmen,
- temporäres Verzeichnis anlegen,
- Eingabedaten vorbereiten.

### Act

Der Test führt genau das Verhalten aus, das geprüft werden soll.

### Assert

Der Test vergleicht das tatsächliche Ergebnis mit einer konkreten Erwartung.

Beispiel:

```powershell
It 'converts a null field value to an empty string' {
    # Arrange
    $row = [pscustomobject]@{
        Name = $null
    }

    $mapping = @{
        TextField = 'Name'
    }

    # Act
    $result = ConvertTo-FieldMap `
        -Row $row `
        -FieldToColumn $mapping

    # Assert
    $result['TextField'] | Should -BeExactly ''
}
```

Bei Fehlerpfaden können Ausführung und Assertion in einem Scriptblock kombiniert werden:

```powershell
It 'throws when a mapped column is missing from the data row' {
    # Arrange
    $row = [pscustomobject]@{
        ExistingColumn = 'value'
    }

    $mapping = @{
        TextField = 'MissingColumn'
    }

    # Act und Assert
    {
        ConvertTo-FieldMap `
            -Row $row `
            -FieldToColumn $mapping
    } | Should -Throw -ExpectedMessage '*MissingColumn*'
}
```

## Pester-Blöcke

### `BeforeAll`

`BeforeAll` wird einmal für den jeweiligen Gültigkeitsbereich ausgeführt. Geeignete Aufgaben sind:

- unveränderliche Funktionen dot-sourcen,
- iText laden,
- unveränderliche Fixture-Pfade bestimmen,
- gemeinsame Hilfsfunktionen definieren.

Veränderlicher Zustand, der von einem Test beeinflusst werden kann, gehört nicht in `BeforeAll`.

Platzierung (gültig für Pester 5, das unterstützte Ziel):

- Ein `BeforeAll` auf Datei-Ebene (außerhalb aller `Describe`) gilt für die ganze Datei — dort werden gemeinsame Funktionen per Dot-Sourcing geladen, damit jeder `Describe`-Block sie sieht.
- Ein `BeforeAll` innerhalb eines `Describe` ist nur in diesem Block sichtbar; benachbarte `Describe`-Blöcke sehen ihn nicht.
- Pro Block maximal ein `BeforeAll`: Pester 5 führt von mehreren `BeforeAll` in einem Block nur den letzten aus (Pester 6 führt alle aus — gegen Pester 6 geschriebene Tests schlagen deshalb unter Pester 5 fehl). Mehrere Setup-Schritte in einen Block zusammenführen.

### `BeforeEach`

`BeforeEach` wird vor jedem `It`-Block ausgeführt. Geeignete Aufgaben sind:

- frisches temporäres Verzeichnis erstellen,
- neue Testobjekte erzeugen,
- Umgebungsvariablen für den jeweiligen Test setzen,
- veränderlichen Zustand initialisieren.

### `AfterEach`

`AfterEach` stellt den Zustand nach jedem Test wieder her. Dazu gehören:

- temporäre Dateien entfernen,
- gesetzte Umgebungsvariablen zurücksetzen,
- geöffnete Ressourcen schließen,
- andere testbezogene Seiteneffekte beseitigen.

### `Context`

`Context` kann verwendet werden, wenn ein `Describe`-Block mehrere klar unterscheidbare Bedingungen enthält.

```powershell
Describe 'Resolve-Mapping' {
    Context 'when the input is a file path' {
        It 'loads and validates the JSON mapping' {
            # ...
        }
    }

    Context 'when the input is a raw JSON string' {
        It 'parses and validates the JSON mapping' {
            # ...
        }
    }
}
```

`Context` sollte nur eingesetzt werden, wenn die zusätzliche Ebene die Lesbarkeit verbessert.

## Testnamen

Testnamen beschreiben das garantierte Verhalten in verständlicher Sprache.

Empfohlenes Muster:

```powershell
It '<expected behavior in plain English>' {
    # ...
}
```

Beispiele:

```powershell
Describe 'Import-iText' {
    It 'loads all iText assemblies from lib on the first call' {
        # ...
    }

    It 'is idempotent when called more than once' {
        # ...
    }

    It 'throws when the library directory does not exist' {
        # ...
    }
}

Describe 'ConvertTo-FieldMap' {
    It 'maps PDF field names to data columns' {
        # ...
    }

    It 'throws when a mapped column is missing from the data row' {
        # ...
    }

    It 'converts a null data value to an empty string' {
        # ...
    }
}
```

Nicht empfohlen:

```powershell
It 'test 1' { }
It 'works' { }
It 'calls helper function' { }
```

Ein guter Testname erklärt, was für Benutzer oder aufrufenden Code garantiert wird. Er beschreibt nicht unnötig die interne Implementierung.

## Assertions

Typische Assertions mit Pester 5:

```powershell
$result | Should -Be 42

$result | Should -BeExactly 'abc'

$value | Should -BeLike '*pattern*'

$values | Should -Contain 'Textfeld 1'

$values | Should -HaveCount 4

$outputPath | Should -Exist

$value | Should -BeNullOrEmpty

{ Invoke-Something } | Should -Throw

{
    Invoke-Something
} | Should -Throw -ExpectedMessage '*not found*'

{
    Invoke-Something
} | Should -Not -Throw
```

Assertions sollen möglichst konkret sein.

Bevorzugt:

```powershell
$result | Should -BeExactly 'Hallo'
```

Weniger aussagekräftig:

```powershell
$result | Should -Not -BeNullOrEmpty
```

Bei Collections sollte nicht nur deren Existenz geprüft werden. Wenn Anzahl, Reihenfolge oder konkrete Werte Teil des Vertrags sind, müssen diese Eigenschaften ausdrücklich getestet werden.

## Verhalten statt Implementierung testen

Tests sollen beobachtbares Verhalten prüfen:

- erzeugte Dateien,
- PDF-Feldwerte,
- Rückgabewerte,
- Exceptions und Fehlermeldungen,
- Exitcodes,
- unveränderte Eingabedateien,
- erlaubte oder abgelehnte Eingabeformate.

Tests sollten normalerweise nicht davon abhängen:

- welche interne Hilfsfunktion aufgerufen wurde,
- wie viele interne Zwischenschritte ausgeführt wurden,
- in welcher privaten Datenstruktur Zwischenergebnisse gespeichert werden,
- wie eine Funktion intern refaktoriert wurde.

Dadurch bleiben Tests bei internen Refactorings stabil, solange das zugesicherte Verhalten unverändert bleibt.

## Mocking und Test-Doubles

Mocks werden nur verwendet, wenn eine externe oder schwer kontrollierbare Grenze isoliert werden muss.

Für FillPDF werden bevorzugt:

- reale Funktionen,
- reale iText-Assemblies aus `lib/`,
- synthetische PDF-Fixtures,
- synthetische CSV- und XLSX-Daten,
- temporäre Ausgabeverzeichnisse,
- echte Kindprozesse im Smoke-Test.

Nicht unnötig mocken:

- interne Helper-Funktionen,
- reine Datentransformationen,
- iText selbst,
- PDF-Fixtures,
- das Dateisystem, wenn ein temporäres Verzeichnis ausreicht.

Ein Mock ist gerechtfertigt, wenn die reale Abhängigkeit nicht deterministisch, nicht sicher oder im Test nicht verfügbar ist. Der Test sollte dann weiterhin den Zustand oder das Ergebnis prüfen und nicht ausschließlich die Anzahl interner Aufrufe.

## Testabdeckung nach Bereichen

### `Import-iText`

Mindestens relevante Szenarien:

- Assemblies werden beim ersten Aufruf geladen.
- Wiederholtes Laden ist idempotent.
- Ein fehlendes Bibliotheksverzeichnis erzeugt einen definierten Fehler.
- Für die aktuelle Runtime wird ein geeigneter TFM-Ordner ausgewählt.
- iText-Typen werden erst nach erfolgreichem Import verwendet.

### CSV-Import

Mindestens relevante Szenarien:

- Semikolongetrennte Daten werden korrekt gelesen.
- Die angegebene Codierung wird berücksichtigt.
- Leere Zeilen werden entsprechend dem definierten Verhalten behandelt.
- Eine Datei mit Kopfzeile, aber ohne Datenzeilen, erzeugt einen Fehler.
- Fehlerhafte oder nicht lesbare Eingaben liefern eine verständliche Fehlermeldung.

### XLSX-Import

Mindestens relevante Szenarien:

- Das erste Arbeitsblatt wird gelesen.
- Weitere Arbeitsblätter werden nicht versehentlich verarbeitet.
- Eine Arbeitsmappe ohne Datenzeilen erzeugt einen Fehler.
- Ein fehlendes `ImportExcel`-Modul erzeugt eine verständliche Fehlermeldung.
- Zellwerte werden entsprechend dem definierten Datenvertrag weitergegeben.

### Auswahl des Datenformats

Mindestens relevante Szenarien:

- `.csv` verwendet den CSV-Reader.
- `.xlsx` verwendet den XLSX-Reader.
- `.xls`, `.xlsm` und unbekannte Dateiendungen werden abgelehnt.
- Es erfolgt kein stiller Fallback auf einen anderen Reader.
- Objekt- und JSON-Eingaben werden entsprechend ihrem definierten Vertrag verarbeitet.

### Mapping

Mindestens relevante Szenarien:

- PDF-Feldnamen werden den richtigen Datenquellen zugeordnet.
- Eine fehlende Spalte erzeugt einen definierten Fehler.
- `null` wird als leere Zeichenkette behandelt.
- Kurzform und erweitertes Mapping bleiben kompatibel.
- Die Quellen `column`, `variable`, `env`, `value` und `concat` werden korrekt aufgelöst.
- `dateFormat`, `separator` und `map` werden entsprechend ihrem Vertrag angewendet.
- Ungültige Kombinationen oder unbekannte Schlüssel werden abgelehnt.
- Fehlermeldungen nennen Referenzen, geben aber keine vertraulichen Werte aus.

### PDF-Füllung

Mindestens relevante Szenarien:

- Textwerte können aus einer unflattened Ausgabe wieder ausgelesen werden.
- Checkbox- und Radiofeldwerte werden korrekt verarbeitet.
- Unbekannte PDF-Felder erzeugen einen definierten Fehler.
- Standardmäßig wird das AcroForm geglättet.
- Mit `-NoFlatten` bleiben Formularfelder bearbeitbar.
- Choice-Field-Appearances werden entsprechend der implementierten Reparaturlogik behandelt.
- Korrekt platzierte Appearances werden nicht verändert.
- Die Eingabevorlage wird niemals überschrieben.

### CLI und Prozessisolation

Mindestens relevante Szenarien:

- gültige Argumente führen zu Exitcode `0`,
- ungültige Eingaben führen zu Exitcode `1`,
- Fehlermeldungen werden auf dem Fehlerkanal ausgegeben,
- die erwartete Anzahl an PDFs wird erzeugt,
- die Dateinamen entsprechen dem definierten Schema,
- Objektparameter überstehen die Prozessgrenze,
- große JSON-Payloads werden über den vorgesehenen Fallback transportiert,
- der Exitcode des isolierten Kindprozesses wird an den Aufrufer weitergegeben.

### Ausgabesicherheit

Mindestens relevante Szenarien:

- Ausgaben werden ausschließlich im vorgesehenen Ausgabeverzeichnis erzeugt.
- Die Eingabe-PDF bleibt unverändert.
- Ungültige Mappings werden geprüft, bevor die erste Ausgabe geschrieben wird.
- Teilweise Ausgaben bei früh erkennbaren Validierungsfehlern werden vermieden.
- Tests verwenden keine produktiven Daten und keine echten personenbezogenen Informationen.

## Happy Path, Grenzfälle und Fehlerpfade

Jede neue Funktionalität sollte in mehreren Kategorien geprüft werden.

| Kategorie | Zweck | Beispiel |
|---|---|---|
| Normalfall | erwartete Eingabe liefert erwartete Ausgabe | gültiges Mapping füllt ein Textfeld |
| Grenzfall | seltene, aber gültige Eingabe | leere Zeichenkette oder genau eine Datenzeile |
| Validierung | ungültige Eingabe wird früh abgelehnt | unbekanntes PDF-Feld |
| Fehlerpfad | Fehler ist definiert und verständlich | fehlende Eingabedatei |
| Seiteneffekt | unbeabsichtigte Änderungen bleiben aus | Vorlage bleibt unverändert |
| Regression | bereits behobener Fehler bleibt behoben | korrigierte Choice-Field-Appearance |

Nicht jede Funktion benötigt in jeder Kategorie einen eigenen Test. Die Auswahl richtet sich nach ihrem Vertrag und ihren Risiken. Relevante Fehlerpfade dürfen jedoch nicht ausschließlich manuell geprüft werden.

## Test-Driven Development

Für neues Verhalten und Bugfixes gilt:

```text
RED → GREEN → REFACTOR
```

### RED

Zuerst wird ein Test geschrieben, der das gewünschte Verhalten beschreibt und mit dem aktuellen Code fehlschlägt.

Bei einem Bugfix muss der Test den gemeldeten oder reproduzierten Fehler nachweisen. Ein Test, der bereits vor der Änderung erfolgreich ist, belegt die Regression nicht.

### GREEN

Anschließend wird nur so viel Produktivcode geändert, dass der neue Test erfolgreich wird.

Während dieser Phase kann der fokussierte Test wiederholt ausgeführt werden:

```powershell
Invoke-Pester `
    -Path ./test/RelevantComponent.Tests.ps1 `
    -Output Detailed
```

### REFACTOR

Nach dem grünen Testlauf kann die Implementierung verbessert werden. Dabei müssen die bestehenden Tests weiterhin erfolgreich sein.

### Abschluss

Nach dem fokussierten Zyklus folgen immer:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"
pwsh -File test/test_FillPDF.ps1
```

Ein Bugfix ohne reproduzierenden Regressionstest sollte vermieden werden.

## Anti-Patterns

| Anti-Pattern | Problem | Besserer Ansatz |
|---|---|---|
| Implementierungsdetails testen | Refactorings brechen Tests ohne Verhaltensänderung | Ausgaben, Zustände und Fehlerverhalten prüfen |
| Gemeinsamer veränderlicher Zustand | Tests beeinflussen sich gegenseitig | frischen Zustand in `BeforeEach` erzeugen |
| Ausgaben nach `out/` schreiben | alte oder manuelle Dateien verfälschen Ergebnisse | eigenes temporäres Verzeichnis je Test |
| iText mocken | der Test entfernt sich vom realen PDF-Verhalten | reale DLLs und synthetische PDFs verwenden |
| Nur `Should -Not -BeNullOrEmpty` verwenden | inhaltliche Regressionen bleiben unbemerkt | konkreten erwarteten Wert prüfen |
| Tests überspringen, um einen grünen Lauf zu erhalten | reale Fehler werden verborgen | Ursache beheben oder ungültigen Test entfernen |
| Nur erfolgreiche Pfade testen | Fehlerbehandlung bleibt ungesichert | wichtige Fehler mit `Should -Throw` prüfen |
| Nur manuell prüfen | Erkenntnis geht beim nächsten Lauf verloren | reproduzierbare Prüfung automatisieren |
| Hilfsfunktionen eines anderen Skripts voraussetzen | Test läuft nicht eigenständig | Helper explizit definieren oder gemeinsam bereitstellen |
| Reale personenbezogene Daten verwenden | Datenschutz- und Sicherheitsrisiko | ausschließlich synthetische Fixtures verwenden |

## Neue Tests hinzufügen

Beim Hinzufügen einer Testdatei:

1. Datei als `test/<Komponente>.Tests.ps1` anlegen.
2. `#Requires -Version 7.0` einfügen.
3. Nur die benötigten Funktionen laden.
4. Fixtures relativ zu `$PSScriptRoot` auflösen.
5. Veränderlichen Zustand pro Test neu erzeugen.
6. Ausgaben in ein temporäres Verzeichnis schreiben.
7. Testnamen als beobachtbares Verhalten formulieren.
8. Konkrete Assertions verwenden.
9. Erfolgs-, Grenz- und relevante Fehlerfälle abdecken.
10. Den neuen Test zunächst fokussiert ausführen.
11. Danach die gesamte Pester-Suite ausführen.
12. Abschließend den Smoke-Test ausführen.

## Checkliste vor Abschluss einer Änderung

- [ ] Die Akzeptanzkriterien der Änderung sind durch Tests abgedeckt.
- [ ] Neues Verhalten besitzt mindestens einen Test, der ohne die Änderung fehlschlägt.
- [ ] Ein Bugfix besitzt einen reproduzierenden Regressionstest.
- [ ] Testnamen beschreiben das erwartete Verhalten.
- [ ] Fixtures enthalten ausschließlich synthetische Daten.
- [ ] Pfade werden relativ zu `$PSScriptRoot` aufgelöst.
- [ ] Testausgaben werden in temporäre Verzeichnisse geschrieben.
- [ ] Die Eingabe-PDF wird nicht verändert.
- [ ] Relevante Fehlerpfade sind automatisiert geprüft.
- [ ] Es wurden keine unnötigen Mocks eingeführt.
- [ ] Der fokussierte Test läuft erfolgreich.
- [ ] Die Pester-Suite läuft in einem frischen pwsh-Prozess erfolgreich (One-Liner siehe Hinweis in „Gesamte Pester-Suite“).
- [ ] `pwsh -File test/test_FillPDF.ps1` läuft erfolgreich.
- [ ] Änderungen an Testkonventionen oder Projektstruktur sind dokumentiert.

## Kurzreferenz

```powershell
# Gesamte Pester-Suite — vorher Pester pinnen und in frischem Prozess laufen
# (siehe Hinweis in „Gesamte Pester-Suite"):
#   Import-Module Pester -RequiredVersion 5.7.1
Invoke-Pester -Path ./test -Output Detailed

# Einzelne Testdatei
Invoke-Pester `
    -Path ./test/Set-PdfFormFields.Tests.ps1 `
    -Output Detailed

# Einzelnen Test auswählen
Invoke-Pester `
    -Path ./test `
    -TestName 'loads assemblies' `
    -Output Detailed

# Suite ohne die Vibe-Konfigurationstests (z. B. ohne .vibe/-Verzeichnis im Export)
Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1'

# Smoke-Test
pwsh -File test/test_FillPDF.ps1

# Vollständige Verifikation (frischer Prozess, Pester 5.7.1 gepinnt)
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"
pwsh -File test/test_FillPDF.ps1
```
