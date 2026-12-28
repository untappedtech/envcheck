<#
.SYNOPSIS
    Determines whether an installed version satisfies a configured version.

.DESCRIPTION
    Compares dotted numeric versions component by component.

    Supports trailing "x" wildcards for intentionally unconstrained version
    components. For example:

        8.4.7 matches 8.4.x
        8.4.12 matches 8.4.x
        8.5.0 does not match 8.4.x
        18.20.8 matches 18.x

    Without a wildcard, an exact component-for-component match is required.
#>
function Test-VersionMatch {
    param(
        [Parameter(Mandatory)]
        [string]$Actual,

        [Parameter(Mandatory)]
        [string]$Expected
    )

    if ($Expected.Length -eq 0) {
        return $true
    }

    $actualParts = $Actual.Split('.')
    $expectedParts = $Expected.Split('.')

    for ($i = 0; $i -lt $expectedParts.Count; $i++) {
        $expectedPart = $expectedParts[$i]

        if ($expectedPart -eq 'x') {
            # Once a wildcard is encountered, all remaining
            # components are intentionally unconstrained.
            return $true
        }

        if ($i -ge $actualParts.Count) {
            return $false
        }

        if ($actualParts[$i] -ne $expectedPart) {
            return $false
        }
    }

    # If no wildcard was specified, require an exact component count.
    return $actualParts.Count -eq $expectedParts.Count
}
