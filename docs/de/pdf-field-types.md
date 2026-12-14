# PDF-Feldtypen und die von iText erwarteten Werte

<p align="center">
  <a href="../pdf-field-types.md">English</a> | <a href="pdf-field-types.md">Deutsch</a>
</p>

Welche Werte `PdfFormField.SetValue(...)` pro AcroForm-Feldtyp (`/FT`) erwartet — die
Referenz, um Mapping-Dateien und Daten für eine beliebige PDF-Vorlage zu schreiben.

Verifiziert gegen das vendored **iText 9.8.1.1** in `lib/` (per Reflection der Assemblies
und Runtime-Probes auf `test/pdf-templates/test.pdf`), nicht nur aus der Doku übernommen.

## Übersicht

| PDF-Feld | erwarteter Wert für `SetValue` | Feldtyp (`/FT` + `/Ff`-Bits) | Ablage in `/V` |
|---|---|---|---|
| Textfeld | beliebiger String; `""` leert das Feld; `
` bei mehrzeiligen Feldern | `/Tx` | PDF-String |
| Checkbox | On-State-Name **ohne** Schrägstrich (meist `Yes`); aus = `Off` | `/Btn`, Ff=0 | PDF-Name |
| Radiogruppe | Exportwert des gewünschten Kind-Widgets, z. B. `Option1`; `Off` löscht die ganze Gruppe | `/Btn` + Bit 16 (Radio, 32768) | PDF-Name |
| Pushbutton | nicht über `SetValue` befüllbar | `/Btn` + Bit 17 (Pushbutton, 65536) | — |
| Combobox | String; ohne Edit-Flag einer der `/Opt`-Werte | `/Ch` + Bit 18 (Combo, 131072), Bit 19 = Edit (262144) | PDF-String |
| Listenfeld | wie Combobox; Mehrfachauswahl (Bit 22, 2097152) über `/V` + `/I` | `/Ch` ohne Bit 18 | PDF-String/Array |
| Signaturfeld | nicht über `SetValue` setzbar — nur `PdfSigner` mit Zertifikat | `/Sig` | — |

Alle `SetValue`-Überladungen (`string`, `string+bool`, `string+fontName`,
`string+PdfFont+float`) laufen auf die Zeichenketten-Form hinaus: `/Tx` und `/Ch`
speichern den Wert als PDF-String in `/V`, `/Btn` als PDF-Name.

## Die Typen im Detail

### `/Tx` — Textfeld

Jeder String ist zulässig, `""` löscht den Inhalt. Mehrzeilige Felder (`/Ff` Bit 13)
nehmen `
` entgegen, Comb-Felder (`/MaxLen` gesetzt) verteilen den String auf die
einzelnen Zellen. Probe: `Textfeld 1`/`Textfeld 2` in `test.pdf` — `/Tx`, Ff=0.

### `/Btn` — Checkbox

Der Wert ist der **On-State-Name aus dem `/AP /N`-Dictionary des Widgets, ohne führenden
Schrägstrich** — in den meisten Vorlagen `Yes`, aber beliebig vom Vorlagenautor wählbar
(`1`, `On`, …). `Off` (iText-Konstante `PdfName.Off`) schaltet aus. Die gültigen States
liefert `field.GetAppearanceStates()`; bei `Markierfeld 1`/`Markierfeld 2` in `test.pdf`
(Ff=0, also Checkbox) ist das `[Off, Yes]`.

Zwei probe-belegte Fallstricke:

- **iText validiert nicht.** `SetValue("Bogus")` auf einer Checkbox wirft nicht, sondern
  schreibt `/V=/Bogus` und `/AS=/Bogus` — ein State ohne Appearance-Stream, die Box
  rendert leer. Der Wert muss wirklich einem `/AP /N`-Eintrag entsprechen.
- **Der Schrägstrich wird nicht entfernt.** `SetValue("/Yes")` schreibt `//Yes` (doppelter
  Schrägstrich, kaputt). Deshalb streicht FillPDF in `functions/Set-PdfFormFields.ps1`
  den führenden `/` bei `/Btn`-Feldern — in Daten- und Mapping-Dateien steht die
  PDF-Namensnotation (`/Yes`, `/Off`).

### `/Btn` + Radio-Flag — Radiogruppe

Die Gruppe ist **ein** Feld mit mehreren Kind-Widgets; jedes Kind hat seinen eigenen
Exportwert (On-State-Name). `SetValue("Option1")` wählt genau dieses Kind aus und schaltet
alle anderen aus; `Off` löscht die gesamte Gruppe (außer Bit 15, NoToggleToOff, ist
gesetzt). Der Wert muss der Exportwert eines der Kids sein — dieselbe
Appearance-State-Regel wie bei der Checkbox, nur pro Kind.

### `/Btn` + Pushbutton-Flag

Pushbuttons haben keinen Wert; `SetValue` ist nicht sinnvoll anwendbar.

### `/Ch` — Combobox und Listenfeld

Der Wert ist ein String, bei `[Export, Anzeige]`-Paaren in `/Opt` der **Exportwert** (die
Anzeige erscheint im Feld). Mit Edit-Flag (Bit 19) ist freier Text erlaubt, ohne Edit-Flag
sollte der Wert einem `/Opt`-Eintrag entsprechen. iText erzwingt das nicht — Probe auf
`Kombinationsfeld 1` in `test.pdf` (`/Ch`, Ff=393216 = Combo+Edit, `/Opt`:
`Eintrag1, Eintrag2, Eintrag3`): `SetValue` akzeptiert beliebige Strings
(`"NichtInOpt"` wird geschrieben), Viewer zeigen auf nicht-editierbaren Comboboxen aber
möglicherweise nichts an. Die Optionen liefert `field.GetOptions()`.

Mehrfachauswahllisten (Bit 22) benötigen mehrere Werte in `/V` + `/I`; die
`SetValue(string)`-Überladungen decken das nicht ab.

### `/Sig` — Signaturfeld

Nicht mit Klartext befüllbar. Signieren erfordert `PdfSigner` mit Zertifikat
(`iText.sign`); die BouncyCastle-Pakete sind bewusst nicht vendored (ADR 0001), daher
ist PDF-Signatur in FillPDF nicht enthalten.

## Gültige Werte einer Vorlage auslesen

So liest man Feldtypen und die erlaubten Werte direkt aus einer PDF aus:

```powershell
. ./functions/Import-iText.ps1; Import-iText
. ./functions/Get-PdfFieldNames.ps1
$path = 'test/pdf-templates/test.pdf'
$doc = [iText.Kernel.Pdf.PdfDocument]::new([iText.Kernel.Pdf.PdfReader]::new($path))
$form = [iText.Forms.PdfAcroForm]::GetAcroForm($doc, $false)
foreach ($name in Get-PdfFieldNames -Path $path) {
    $f = $form.GetField($name)
    $type = $f.GetFormType().ToString()
    $extra = ''
    if ($type -eq '/Btn') { $extra = ' Appearance-States: ' + ($f.GetAppearanceStates() -join ', ') }
    elseif ($type -eq '/Ch') {
        $opts = foreach ($o in $f.GetOptions()) {
            if ($o -is [iText.Kernel.Pdf.PdfArray]) { $p = $o.ToArray(); "$([iText.Kernel.Pdf.PdfString]$p[0]).ToUnicodeString()) -> $([iText.Kernel.Pdf.PdfString]$p[1]).ToUnicodeString())" }
            else { ([iText.Kernel.Pdf.PdfString]$o).ToUnicodeString() }
        }
        $extra = ' /Opt: ' + ($opts -join ', ')
    }
    '{0,-20} {1}  Ff={2}{3}' -f $name, $type, $f.GetFieldFlags(), $extra
}
$doc.Close()
```

Ausgabe für `test.pdf`:

```
Kombinationsfeld 1   /Ch  Ff=393216 /Opt: Eintrag1, Eintrag2, Eintrag3
Markierfeld 1        /Btn  Ff=0 Appearance-States: Off, Yes
Markierfeld 2        /Btn  Ff=0 Appearance-States: Off, Yes
Textfeld 1           /Tx  Ff=0
Textfeld 2           /Tx  Ff=0
```

## Konventionen in FillPDF

- **Daten (CSV/XLSX) und `map`-Ziele für `/Btn`** (Checkbox, Radio): PDF-Namensnotation
  mit Schrägstrich — `/Yes`, `/Off`. `Set-PdfFormFields` streicht den führenden `/` bei
  `/Btn`-Feldern, damit der Wert zum Appearance-State passt.
- **`/Ch`** (Combo/Liste): nackter Exportwert aus `/Opt`, z. B. `Eintrag2` — hier wird
  nichts gestrippt, ein `/Eintrag2` wäre falsch.
- **`/Tx`**: beliebiger String; leere Zelle = leere Zeichenkette = Feld wird geleert.
- Die Kurzform `"Feld": "Spalte"` funktioniert für alle Typen; der Datensatzwert wird
  1:1 übernommen (bei `/Btn` inklusive Slash-Strip).
