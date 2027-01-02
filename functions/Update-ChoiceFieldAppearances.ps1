# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

function Update-ChoiceFieldAppearances {
    <#
    .SYNOPSIS
        Repariert die Textgrundlinie in den Appearance-Streams von Auswahlfeldern (/Ch).

    .DESCRIPTION
        Problem: iText 9.8.1.1 erzeugt beim SetValue eines /Ch-Feldes den Appearance-Stream
        /AP /N neu und legt die Grundlinie (baseline) des ersten Td-Operators auf die
        Unterkante einer zentrierten Zeilenbox. Ist das Widget kürzer als diese Zeilenbox
        (z. B. die ~14,2 pt hohen Auswahlfelder in test_Notenzeugnis.pdf bei 10,5 pt Schrift,
        Zeilenbox ~15,8 pt), liegt die Grundlinie damit unterhalb der Widget-Unterkante
        (negativer y-Wert) und der Text wird unten abgeschnitten
        (Analyse: docs/analyses/ERROR_choice-field-appearance-shift/).

        Diese Funktion schreibt den y-Operanden des ersten Td im /AP /N jedes /Ch-Widgets so
        um, dass die Glyphen-Zeilenbox vertikal im Widget zentriert ist:

            y = (h - (ascent + |descent|) * size / 1000) / 2 + |descent| * size / 1000

        Bedeutung der Größen:
        - h: Höhe des Widget-Rechtecks /Rect. Im Appearance-Stream ist der Koordinatenursprung
          die linke untere Ecke des Widgets (BBox 0 0 w h, Clip-Pfad `0 0 w h re W n`), daher
          ist y = 0 die Widget-Unterkante; y < 0 liegt unterhalb des Widgets.
        - size: Schriftgröße in pt aus dem Tf-Operator des Streams (z. B. `/F1 10.5 Tf`).
        - ascent, descent: Ascent und Descent aus dem /FontDescriptor der Appearance-Schrift,
          in Font-Units — 1000 Font-Units = 1 em = die Schriftgröße size in pt (Descent ist
          per Definition negativ). ascent + |descent| ist die Zeilenbox (line box), die die
          Glyphen maximal einnehmen; |descent| ist der Abstand der Grundlinie zum unteren
          Rand dieser Box. Zentriert man die Zeilenbox im Widget und addiert |descent|, liegt
          die Grundlinie genau in der Mitte der Glyphen.

        Nur der y-Operand des ersten Td wird ersetzt, der Rest des Streams bleibt
        byte-identisch. Das Rückschreiben erfolgt über PdfStream.SetData mit den raw
        (dekodierten) Bytes: SetData entfernt /Filter (z. B. /FlateDecode, die
        zlib-Kompression des Streams) selbst aus dem Dictionary, beim Schreiben des Dokuments
        wird der Stream automatisch wieder komprimiert (iText-API-Doku, Task-1-Probe im Plan).

        Es werden nur negative Grundlinien korrigiert, und nur wenn die zentrierte Grundlinie
        höher liegt als die vorhandene — dadurch ist die Funktion idempotent (ein zweiter Pass
        patcht nichts, auch nicht bei Widgets, die kürzer als die Zeilenbox sind und deren
        zentrierte Grundlinie damit selbst negativ bleibt) und ein künftiges iText-Update, das
        die Platzierung selbst korrigiert, macht die Reparatur zum No-Op. Widgets, deren
        Fontmetriken nicht aufgelöst werden können, werden übersprungen (nie geraten).
        Andere Feldtypen (/Tx = Textfeld, /Btn = Button/Checkbox) werden nicht angefasst.

        PDF-Begriffe kurz erklärt:
        - AcroForm: das interaktive Formular-Wörterbuch eines PDF; PdfAcroForm.GetAcroForm
          liefert das geöffnete Form-Objekt, GetAllFormFields() die Felder (Name -> Feld).
        - /Ch, /Tx, /Btn: Feldtypen (FT) im Formular — /Ch = Auswahlfeld (Kombinationsfeld/
          Listenfeld), /Tx = Textfeld, /Btn = Button.
        - /AP /N: Appearance-Dictionary des Widgets, /N = der normale Appearance-Stream (die
          Darstellung im Ruhezustand; BBox = Widget-Ausdehnung, hier immer 0 0 w h). /N kann
          theoretisch auch ein Zustands-Dictionary sein (bei /Btn je State ein Stream).
        - /Rect: Widget-Rechteck in Seitenkoordinaten [x1 y1 x2 y2]; Höhe h = y2 - y1.
        - BT ... ET: Begin/End Text object — alles zwischen BT und ET sind Textoperatoren.
          Tf setzt Schriftart und -größe (Ressourcenname + pt), Td setzt die Textposition
          (x y, in Appearance-Streams relativ zum Widget-Ursprung), Tj zeigt eine
          Zeichenkette an (show text).
        - /DA: Default Appearance des Feldes (Standard-Darstellung, z. B.
          `/BerlinType-Regular 10.5 Tf 0 g` = Schrift 10,5 pt, Füllfarbe Schwarz); iText
          übernimmt die Schrift daraus in den generierten Stream.
        - /DR: Default Resources — benannte Ressourcen (vor allem /Font: Name -> Schrift),
          die das Feld bzw. das AcroForm für /DA zur Verfügung stellt.
        - /FontDescriptor: Schriftbeschreibung; Ascent/Descent/CapHeight in Font-Units
          (1000 = 1 em). Ascent = Höhe über der Grundlinie, Descent = Tiefe darunter (negativ).
        - /Filter /FlateDecode: Stream ist zlib-komprimiert; GetBytes($true) dekodiert,
          SetData erwartet die dekodierten (raw) Bytes.
        - ISO-8859-1: Byte-Dekodierung des Stream-Inhalts — PDF-Operatoren und Namen sind
          ASCII-kompatibel, die Appearance-Streams hier Latin-1.

        Setzt voraus, dass die iText-Assemblies zuvor geladen wurden (Import-iText.ps1
        dot-sourcen und Import-iText aufrufen).

    .PARAMETER Form
        Das geöffnete PdfAcroForm (iText.Forms.PdfAcroForm), dessen /Ch-Felder repariert
        werden sollen — z. B. das Form-Objekt aus Set-PdfFormFields nach dem SetValue.

    .OUTPUTS
        Die Anzahl der reparierten Appearance-Streams (int).
    #>
    [CmdletBinding()]
    param(
        [iText.Forms.PdfAcroForm]$Form
    )

    # KeySet-Walk statt statischem [PdfName]::-Zugriff (wirft wegen CLS-Inkompatibilität
    # „differs only in letter casing“): liefert den Wert des Eintrags $Name im
    # PdfDictionary $Obj (Schlüssel sind PdfName-Objekte, z. B. /AP) oder $null.
    function Get-PdfDictEntry($Obj, [string]$Name) {
        if ($null -eq $Obj) { return $null }
        foreach ($k in $Obj.KeySet()) {
            if ("$k".TrimStart('/') -eq $Name) { return $Obj.Get($k, $true) }
        }
        return $null
    }

    # PdfNumber -> double; ToString() von PdfNumber ist kulturunabhängig (z. B. "-287").
    function ConvertTo-Double($Obj) {
        return [double]::Parse("$Obj", [System.Globalization.CultureInfo]::InvariantCulture)
    }

    # Ascent/Descent (Font-Units, 1000 pro em) der Appearance-Schrift $FontName (Ressourcenname
    # ohne führenden Schrägstrich, z. B. "F1"). Auflösung: /Resources /Font des Streams, dann
    # /DR des Feldes, dann /DR des AcroForm — dort heißt die Schrift evtl. anders, daher wird
    # der /DA-Name des Feldes nicht verwendet, sondern der Tf-Name aus dem Stream selbst.
    # Rückgabe $null, wenn die Metriken nicht vollständig aufgelöst werden können.
    function Get-FontMetrics($Stream, $FieldDict, $FormDict, [string]$FontName) {
        $resourceRoots = @(
            (Get-PdfDictEntry (Get-PdfDictEntry $Stream 'Resources') 'Font'),
            (Get-PdfDictEntry (Get-PdfDictEntry $FieldDict 'DR') 'Font'),
            (Get-PdfDictEntry (Get-PdfDictEntry $FormDict 'DR') 'Font')
        )
        foreach ($fonts in $resourceRoots) {
            if ($null -eq $fonts) { continue }
            foreach ($fk in $fonts.KeySet()) {
                if ("$fk".TrimStart('/') -ne $FontName) { continue }
                $fontDict = $fonts.Get($fk, $true)
                $descriptor = Get-PdfDictEntry $fontDict 'FontDescriptor'
                $ascent = Get-PdfDictEntry $descriptor 'Ascent'
                $descent = Get-PdfDictEntry $descriptor 'Descent'
                if ($null -eq $ascent -or $null -eq $descent) { return $null }
                return @{ Ascent = (ConvertTo-Double $ascent); Descent = (ConvertTo-Double $descent) }
            }
        }
        return $null
    }

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $repaired = 0

    $fields = $Form.GetAllFormFields()
    foreach ($fieldName in @($fields.Keys)) {
        $field = $fields[$fieldName]
        # GetFormType() liefert ein PdfName; "$..." ergibt "/Ch", "/Tx", "/Btn" usw.
        if ("$($field.GetFormType())" -ne '/Ch') {
            continue 
        }
        $fieldDict = $field.GetPdfObject()

        foreach ($widget in $field.GetWidgets()) {
            $ap = Get-PdfDictEntry $widget.GetPdfObject() 'AP'
            $n = Get-PdfDictEntry $ap 'N'
            if ($null -eq $n) {
                continue 
            }

            # /N ist meist ein einzelner Stream, kann aber auch ein Zustands-Dictionary sein
            # (jede State -> eigener Stream); beides durchlaufen.
            $streams = @()
            if ($n -is [iText.Kernel.Pdf.PdfStream]) { 
                $streams = @($n) 
            }
            else {
                foreach ($state in $n.KeySet()) {
                    $s = $n.Get($state, $true)
                    if ($s -is [iText.Kernel.Pdf.PdfStream]) { 
                        $streams += @($s) 
                    }
                }
            }

            foreach ($stream in $streams) {
                # GetBytes($true) dekodiert /Filter (z. B. /FlateDecode); als Latin-1 lesen.
                # TODO: Welche Einschränkungen könnten durch das Encoding entstehen?
                $text = [System.Text.Encoding]::GetEncoding('ISO-8859-1').GetString($stream.GetBytes($true))

                # erster Tf-Operator: Schrift-Ressourcenname + Größe, z. B. "/F1 10.5 Tf"
                $tfMatch = [regex]::Match($text, '(?<font>/[^\s]+)\s+(?<size>-?[\d.]+)\s+Tf')
                # erster Td-Operator: x y der Textposition, z. B. "1.5 -0.80591 Td"
                $tdMatch = [regex]::Match($text, '(?<x>-?[\d.]+)\s+(?<y>-?[\d.]+)\s+Td')
                if (-not $tfMatch.Success -or -not $tdMatch.Success) { 
                    continue 
                }

                $y = [double]::Parse($tdMatch.Groups['y'].Value, $invariant)
                # Guard: nur kaputte Platzierungen anfassen — y >= 0 liegt innerhalb des Widgets.
                if ($y -ge 0) { 
                    continue 
                }

                $fontName = $tfMatch.Groups['font'].Value.TrimStart('/')
                $size = [double]::Parse($tfMatch.Groups['size'].Value, $invariant)
                $metrics = Get-FontMetrics $stream $fieldDict $Form.GetPdfObject() $fontName
                if ($null -eq $metrics) { 
                    continue 
                }

                # h = Widget-Höhe aus /Rect (y2 - y1)
                $h = $widget.GetRectangle().ToRectangle().GetHeight()
                # Zeilenbox = (ascent - descent) * size/1000, da descent < 0;
                # Grundlinie = zentrierte Box + |descent| Abstand zum Boxboden
                $lineBox = ($metrics.Ascent - $metrics.Descent) * $size / 1000
                $descentDepth = -$metrics.Descent * $size / 1000
                $correctedY = ($h - $lineBox) / 2 + $descentDepth
                # Guard: nicht erneut patchen, wenn die zentrierte Grundlinie nicht höher liegt
                # (Idempotenz; bei h < Zeilenbox bleibt die zentrierte Grundlinie selbst < 0)
                if ($correctedY -le $y) { 
                    continue 
                }

                # nur das y-Token des ersten Td ersetzen — Rest des Streams byte-identisch.
                # Format '0.#####': bis zu 5 Nachkommastellen, kulturunabhängig (iText schreibt
                # z. B. "-0.80591"; Dezimalpunkt statt Komma, wie PDF es verlangt).
                $newY = $correctedY.ToString('0.#####', $invariant)
                $yGroup = $tdMatch.Groups['y']
                $newText = $text.Substring(0, $yGroup.Index) + $newY + $text.Substring($yGroup.Index + $yGroup.Length)
                # SetData erwartet raw (dekodierte) Bytes und entfernt /Filter selbst;
                # der Writer komprimiert beim Schließen automatisch neu (FlateDecode).
                $stream.SetData([System.Text.Encoding]::GetEncoding('ISO-8859-1').GetBytes($newText))
                $repaired++
            }
        }
    }

    return $repaired
}
