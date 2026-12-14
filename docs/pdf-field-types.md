# PDF field types and the values iText expects

<p align="center">
  <a href="pdf-field-types.md">English</a> | <a href="de/pdf-field-types.md">Deutsch</a>
</p>

Which values `PdfFormField.SetValue(...)` expects per AcroForm field type (`/FT`) — the
reference for writing mapping files and data for any PDF template.

Verified against the vendored **iText 9.8.1.1** in `lib/` (via reflection over the
assemblies and runtime probes on `test/pdf-templates/test.pdf`), not just taken from the
docs.

## Overview

| PDF field | expected value for `SetValue` | field type (`/FT` + `/Ff` bits) | storage in `/V` |
|---|---|---|---|
| Text field | any string; `""` clears the field; `\r\n` in multiline fields | `/Tx` | PDF string |
| Checkbox | on-state name **without** slash (usually `Yes`); off = `Off` | `/Btn`, Ff=0 | PDF name |
| Radio group | export value of the desired child widget, e.g. `Option1`; `Off` clears the whole group | `/Btn` + bit 16 (Radio, 32768) | PDF name |
| Pushbutton | cannot be filled via `SetValue` | `/Btn` + bit 17 (Pushbutton, 65536) | — |
| Combobox | string; without the edit flag one of the `/Opt` values | `/Ch` + bit 18 (Combo, 131072), bit 19 = Edit (262144) | PDF string |
| List field | like combobox; multiple selection (bit 22, 2097152) via `/V` + `/I` | `/Ch` without bit 18 | PDF string/array |
| Signature field | cannot be set via `SetValue` — only `PdfSigner` with a certificate | `/Sig` | — |

All `SetValue` overloads (`string`, `string+bool`, `string+fontName`, `string+PdfFont+float`)
reduce to the string form: `/Tx` and `/Ch` store the value as a PDF string in `/V`, `/Btn`
as a PDF name.

## The types in detail

### `/Tx` — text field

Any string is allowed, `""` clears the content. Multiline fields (`/Ff` bit 13) accept
`\r\n`, comb fields (`/MaxLen` set) distribute the string over the individual cells. Probe:
`Textfeld 1`/`Textfeld 2` in `test.pdf` — `/Tx`, Ff=0.

### `/Btn` — checkbox

The value is the **on-state name from the widget's `/AP /N` dictionary, without the leading
slash** — in most templates `Yes`, but freely chosen by the template author (`1`, `On`, …).
`Off` (iText constant `PdfName.Off`) switches off. The valid states are returned by
`field.GetAppearanceStates()`; for `Markierfeld 1`/`Markierfeld 2` in `test.pdf` (Ff=0,
i.e. checkbox) that is `[Off, Yes]`.

Two probe-confirmed pitfalls:

- **iText does not validate.** `SetValue("Bogus")` on a checkbox does not throw, it writes
  `/V=/Bogus` and `/AS=/Bogus` — a state without an appearance stream, the box renders
  empty. The value must really correspond to an `/AP /N` entry.

- **The slash is not removed.** `SetValue("/Yes")` writes `//Yes` (double slash, broken).
  That is why FillPDF strips the leading `/` for `/Btn` fields in
  `functions/Set-PdfFormFields.ps1` — in data and mapping files the PDF name notation
  (`/Yes`, `/Off`) is used.

### `/Btn` + radio flag — radio group

The group is **one** field with several child widgets; each child has its own export value
(on-state name). `SetValue("Option1")` selects exactly that child and switches all others
off; `Off` clears the entire group (unless bit 15, NoToggleToOff, is set). The value must be
the export value of one of the kids — the same appearance-state rule as for the checkbox,
just per child.

### `/Btn` + pushbutton flag

Pushbuttons have no value; `SetValue` is not meaningfully applicable.

### `/Ch` — combobox and list field

The value is a string; with `[export, display]` pairs in `/Opt` it is the **export value**
(the display text appears in the field). With the edit flag (bit 19) free text is allowed;
without the edit flag the value should correspond to an `/Opt` entry. iText does not
enforce this — probe on `Kombinationsfeld 1` in `test.pdf` (`/Ch`, Ff=393216 = Combo+Edit,
`/Opt`: `Eintrag1, Eintrag2, Eintrag3`): `SetValue` accepts arbitrary strings
(`"NichtInOpt"` gets written), but viewers may show nothing on non-editable comboboxes for
such values. The options are returned by `field.GetOptions()`.

Multi-select lists (bit 22) need several values in `/V` + `/I`; the `SetValue(string)`
overloads do not cover that.

### `/Sig` — signature field

Cannot be filled with plain text. Signing requires `PdfSigner` with a certificate
(`iText.sign`); the BouncyCastle packages are deliberately not vendored (ADR 0001), so PDF
signing is not included in FillPDF.

## Reading the valid values of a template

This is how to read field types and the allowed values directly from a PDF:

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

Output for `test.pdf`:

```
Kombinationsfeld 1   /Ch  Ff=393216 /Opt: Eintrag1, Eintrag2, Eintrag3
Markierfeld 1        /Btn  Ff=0 Appearance-States: Off, Yes
Markierfeld 2        /Btn  Ff=0 Appearance-States: Off, Yes
Textfeld 1           /Tx  Ff=0
Textfeld 2           /Tx  Ff=0
```

## Conventions in FillPDF

- **Data (CSV/XLSX) and `map` targets for `/Btn`** (checkbox, radio): PDF name notation with
  slash — `/Yes`, `/Off`. `Set-PdfFormFields` strips the leading `/` for `/Btn` fields so
  the value matches the appearance state.

- **`/Ch`** (combo/list): bare export value from `/Opt`, e.g. `Eintrag2` — nothing is
  stripped here, a `/Eintrag2` would be wrong.

- **`/Tx`**: any string; empty cell = empty string = the field is cleared.

- The short form `"Field": "Column"` works for all types; the record value is taken over
  1:1 (for `/Btn` including the slash strip).
