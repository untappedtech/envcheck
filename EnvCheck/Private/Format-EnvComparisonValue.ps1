<#
.SYNOPSIS
    Formats a single value cell for .env comparison output with masking.
#>
function Format-EnvComparisonValue {
    param(
        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [bool]$Present,

        [string]$Value = '',

        [string[]]$RevealList = @()
    )

    if (-not $Present) {
        return '<missing>'
    }

    if ($Value.Length -eq 0) {
        return '<empty>'
    }

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return '<whitespace>'
    }

    foreach ($revealKey in $RevealList) {
        if ([string]::Equals($revealKey, $Key, [System.StringComparison]::Ordinal)) {
            return $Value
        }
    }

    return '********'
}
