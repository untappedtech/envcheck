<#
.SYNOPSIS
    Records and displays the result of an envcheck validation.

.DESCRIPTION
    Creates a normalized result object, adds it to the script-wide Results
    collection, and writes the result to the console using a color appropriate
    for PASS, WARN, or FAIL.

    Result metadata is also retained for later summary reporting and optional
    Winget remediation.
#>
function Add-CheckResult {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('PASS', 'WARN', 'FAIL')]
        [string]$Status,

        [Parameter(Mandatory)]
        [string]$Category,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Message,

        [bool]$Required = $true,

        [string]$PackageId = '',

        [string]$ExpectedVersion = '',

        [string]$FailureKind = ''
    )

    $result = [pscustomobject]@{
        Status          = $Status
        Category        = $Category
        Name            = $Name
        Message         = $Message
        Required        = $Required
        PackageId       = $PackageId
        ExpectedVersion = $ExpectedVersion
        FailureKind     = $FailureKind
    }

    $script:Results.Add($result)

    $color = switch ($Status) {
        'PASS' {
            'Green'
        }

        'WARN' {
            'Yellow'
        }

        'FAIL' {
            'Red'
        }
    }

    Write-Host (
        '{0,-5} {1,-22} {2}' -f
        $Status,
        $Name,
        $Message
    ) -ForegroundColor $color
}
