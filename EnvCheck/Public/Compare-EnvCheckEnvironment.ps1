<#
.SYNOPSIS
    Compares two .env configuration files and reports drift.

.DESCRIPTION
    Performs read-only parsing and side-by-side comparison of two .env files.
    All populated values are masked by default unless explicitly listed in
    -RevealKeys.

    Returns a structured comparison result object and does not terminate the
    PowerShell host with exit.

.PARAMETER EnvA
    Path to the first .env configuration file (Environment A).

.PARAMETER EnvB
    Path to the second .env configuration file (Environment B).

.PARAMETER Filter
    Optional category filter(s) for displayed rows. Valid values: All,
    MissingFromA, MissingFromB, Different, EmptyVsPopulated, Identical.

.PARAMETER RevealKeys
    Optional list of exact variable names whose values may be revealed.
#>
function Compare-EnvCheckEnvironment {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$EnvA,

        [Parameter(Mandatory)]
        [string]$EnvB,

        [ValidateSet('All', 'MissingFromA', 'MissingFromB', 'Different', 'EmptyVsPopulated', 'Identical')]
        [string[]]$Filter = @('All'),

        [string[]]$RevealKeys = @()
    )

    $parsedA = Read-DotEnvFile -Path $EnvA
    $parsedB = Read-DotEnvFile -Path $EnvB
    $comparisons = @(Compare-DotEnvConfiguration -EnvA $parsedA -EnvB $parsedB)

    $driftCount = Write-EnvComparisonReport `
        -Comparisons $comparisons `
        -PathA $EnvA `
        -PathB $EnvB `
        -Filter $Filter `
        -RevealList $RevealKeys

    $missingFromACount = @($comparisons | Where-Object { $_.Category -eq 'MissingFromA' }).Count
    $missingFromBCount = @($comparisons | Where-Object { $_.Category -eq 'MissingFromB' }).Count
    $differentCount = @($comparisons | Where-Object { $_.Category -eq 'Different' }).Count
    $emptyVsPopulatedCount = @($comparisons | Where-Object { $_.Category -eq 'EmptyVsPopulated' }).Count
    $identicalCount = @($comparisons | Where-Object { $_.Category -eq 'Identical' }).Count

    $maskedComparisons = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $comparisons) {
        $maskedComparisons.Add([pscustomobject]@{
            Key           = $row.Key
            Category      = $row.Category
            CategoryLabel = $row.CategoryLabel
            InA           = $row.InA
            InB           = $row.InB
            ValueA        = (Format-EnvComparisonValue -Key $row.Key -Present $row.InA -Value $row.ValueA -RevealList $RevealKeys)
            ValueB        = (Format-EnvComparisonValue -Key $row.Key -Present $row.InB -Value $row.ValueB -RevealList $RevealKeys)
        })
    }

    return [pscustomobject]@{
        EnvA             = $EnvA
        EnvB             = $EnvB
        Filter           = @($Filter)
        Total            = $comparisons.Count
        MissingFromA     = $missingFromACount
        MissingFromB     = $missingFromBCount
        Different        = $differentCount
        EmptyVsPopulated = $emptyVsPopulatedCount
        Identical        = $identicalCount
        DriftCount       = $driftCount
        HasDrift         = ($driftCount -gt 0)
        Comparisons      = @($maskedComparisons.ToArray())
    }
}
