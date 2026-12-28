<#
.SYNOPSIS
    Retrieves a named value from an envcheck configuration object.

.DESCRIPTION
    Provides uniform access to configuration values regardless of whether the
    configuration came from the embedded PowerShell hashtable or an external
    JSON file converted to a PSCustomObject.

    Returns the supplied default value when the object, property, or value
    does not exist.
#>
function Get-ConfigValue {
    param(
        [Parameter(Mandatory)]
        [object]$Object,

        [Parameter(Mandatory)]
        [string]$Name,

        [object]$Default = $null
    )

    if ($null -eq $Object) {
        return $Default
    }

    # Embedded configuration uses PowerShell hashtables.
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) {
            return $Object[$Name]
        }

        return $Default
    }

    # JSON configuration is converted into PSCustomObject instances.
    $property = $Object.PSObject.Properties[$Name]

    if ($null -eq $property) {
        return $Default
    }

    if ($null -eq $property.Value) {
        return $Default
    }

    return $property.Value
}
