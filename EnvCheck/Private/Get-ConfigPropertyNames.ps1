<#
.SYNOPSIS
    Returns the property names present on a hashtable or PSCustomObject.
#>
function Get-ConfigPropertyNames {
    param(
        [Parameter(Mandatory)]
        [object]$Object
    )

    if ($Object -is [System.Collections.IDictionary]) {
        return @($Object.Keys | ForEach-Object { [string]$_ })
    }

    return @($Object.PSObject.Properties | ForEach-Object { $_.Name })
}
