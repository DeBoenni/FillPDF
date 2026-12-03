function ConvertFrom-MappingJson {
    <#
    .SYNOPSIS
        Zerlegt ein Mapping-JSON (Rohansicht der GUI) in einfache Grid-Einträge und erweiterte
        Specs.

    .DESCRIPTION
        Die Wurzel muss ein JSON-Objekt sein. Ein String-Wert ist die Kurzform Feld → Spalte und
        landet in Simple (Eintrag mit Field und Column); ein Objekt-Wert ist eine erweiterte
        Spec (ADR 0007: variable/env/value/concat + dateFormat/separator/map) und wird
        unverändert in Extended abgelegt (Feldname → Rohwert). Die erweiterte Spec wird nur
        angezeigt/erhalten, nie ausgewertet — die Validierung liegt im Kern (Resolve-Mapping).

    .PARAMETER JsonText
        Der Text des Mapping-JSON.

    .OUTPUTS
        Objekt mit Simple (Array von [pscustomobject]@{ Field; Column }) und Extended
        (ordered dictionary Feldname → Rohwert).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$JsonText
    )

    if ([string]::IsNullOrWhiteSpace($JsonText)) {
        throw 'das Mapping-JSON ist leer'
    }
    try {
        # -AsHashtable: erlaubt leere Feldnamen als Key, damit die eigene Prüfung greift
        $parsed = $JsonText | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    }
    catch {
        throw "das Mapping ist kein gültiges JSON: $($_.Exception.Message)"
    }
    if ($parsed -isnot [System.Collections.IDictionary]) {
        throw 'das Mapping muss ein JSON-Objekt sein (Feldname → Spalte/Spec), kein Array oder Text'
    }

    $simple = @()
    $extended = [ordered]@{}
    foreach ($key in @($parsed.Keys)) {
        $field = [string]$key
        if ([string]::IsNullOrWhiteSpace($field)) {
            throw 'der Feldname im Mapping darf nicht leer sein'
        }
        $value = $parsed[$key]
        if ($value -is [string]) {
            $simple += [pscustomobject]@{ Field = $field; Column = $value }
        }
        elseif ($value -is [System.Collections.IDictionary]) {
            $extended[$field] = $value
        }
        else {
            throw "der Wert von Feld '$field' muss eine Zeichenkette (Spalte) oder ein Objekt (erweiterte Spec) sein"
        }
    }
    return [pscustomobject]@{ Simple = [object[]]$simple; Extended = $extended }
}
