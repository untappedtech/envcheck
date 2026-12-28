<#
.SYNOPSIS
    Validates a software requirement detected through Winget.

.DESCRIPTION
    Checks whether the configured Winget package is installed and, when a
    version requirement is present, validates the detected package version.

    Version requirements support the same wildcard matching used by other
    software checks, such as 8.4.x.

    The PackageId value is also used as the default remediation package
    unless a separate PackageId is explicitly configured.

    Adds the resulting PASS, WARN, or FAIL result to the common envcheck
    result collection.
#>
function Test-PackageRequirement {
    param(
        [Parameter(Mandatory)]
        [object]$Software,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [bool]$Required
    )

    $packageId = Get-ConfigValue `
        -Object $Software `
        -Name 'PackageId' `
        -Default ''

    $expectedVersion = Get-ConfigValue `
        -Object $Software `
        -Name 'Version' `
        -Default ''

    $failureStatus = if ($Required) {
        'FAIL'
    }
    else {
        'WARN'
    }

    # ------------------------------------------------------------------------
    # Detect the package
    # ------------------------------------------------------------------------

    $package = Get-InstalledWingetPackage `
        -PackageId $packageId

    if (-not $package.Success) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message $package.Message `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind $package.FailureKind

        return
    }

    # ------------------------------------------------------------------------
    # Verify that the package is installed
    # ------------------------------------------------------------------------

    if (-not $package.Installed) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message $package.Message `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind 'Missing'

        return
    }

    # ------------------------------------------------------------------------
    # Determine whether version validation is required
    # ------------------------------------------------------------------------

    $hasExpectedVersion = (
        $null -ne $expectedVersion -and
        $expectedVersion.Length -gt 0
    )

    $hasDetectedVersion = (
        $null -ne $package.Version -and
        $package.Version.Length -gt 0
    )

    # If no version is required, presence of the package is sufficient.
    if (-not $hasExpectedVersion) {
        $message = if ($hasDetectedVersion) {
            "$($package.Version) installed"
        }
        else {
            'Installed'
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Software' `
            -Name $Name `
            -Message $message `
            -Required $Required `
            -PackageId $packageId

        return
    }

    # ------------------------------------------------------------------------
    # A version was required, so ensure one could actually be detected
    # ------------------------------------------------------------------------

    if (-not $hasDetectedVersion) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message "Installed, but the package version could not be determined. Expected $expectedVersion." `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind 'VersionDetection'

        return
    }

    # ------------------------------------------------------------------------
    # Compare detected version against the configured version requirement
    #
    # Examples:
    #
    #   Expected 8.4.7 -> exact match required
    #   Expected 8.4.x -> any 8.4 patch version accepted
    #   Expected 8.x   -> any 8.x version accepted
    # ------------------------------------------------------------------------

    $versionMatches = Test-VersionMatch `
        -Actual $package.Version `
        -Expected $expectedVersion

    if (-not $versionMatches) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message "Expected $expectedVersion; found $($package.Version)." `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind 'VersionMismatch'

        return
    }

    # ------------------------------------------------------------------------
    # Requirement satisfied
    # ------------------------------------------------------------------------

    Add-CheckResult `
        -Status 'PASS' `
        -Category 'Software' `
        -Name $Name `
        -Message "$($package.Version) installed (expected $expectedVersion)" `
        -Required $Required `
        -PackageId $packageId `
        -ExpectedVersion $expectedVersion
}
