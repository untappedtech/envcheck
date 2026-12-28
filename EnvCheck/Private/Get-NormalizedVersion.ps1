<#
.SYNOPSIS
    Extracts a normalized numeric version from command output.

.DESCRIPTION
    Searches arbitrary version output for a conventional dotted numeric
    version.

    Prefers three- or four-component versions such as 8.4.7 or 1.2.3.4,
    falling back to two-component versions such as 8.4 when necessary.

    Common prefixes such as "v" and "go" are excluded from the returned value.
#>
function Get-NormalizedVersion {
    param(
        [Parameter(Mandatory)]
        [string]$Text
    )

    if ($null -eq $Text -or $Text.Length -eq 0) {
        return $null
    }

    # Prefer a 3- or 4-component version first.
    #
    # Examples:
    #   8.4.7
    #   18.20.8
    #   1.2.3.4
    #
    # Optional prefixes such as "v" and "go" are ignored.
    $detailedPattern = '(?<!\d)(?:v|go)?(?<version>\d+\.\d+\.\d+(?:\.\d+)?)(?!\d)'

    $match = [regex]::Match(
        $Text,
        $detailedPattern,
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )

    if ($match.Success) {
        return $match.Groups['version'].Value
    }

    # Fall back to a 2-component version only if no more specific version
    # was found.
    #
    # Examples:
    #   8.4
    #   3.12
    $shortPattern = '(?<!\d)(?:v|go)?(?<version>\d+\.\d+)(?!\.\d)(?!\d)'

    $match = [regex]::Match(
        $Text,
        $shortPattern,
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )

    if ($match.Success) {
        return $match.Groups['version'].Value
    }

    return $null
}
