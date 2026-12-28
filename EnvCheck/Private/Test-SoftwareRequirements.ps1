<#
.SYNOPSIS
    Validates all configured software requirements.

.DESCRIPTION
    Coordinates software validation across the supported detection strategies:

        Command
        Service
        PackageId

    Executable-backed requirements are checked for installation, version, and
    applicable service state. Winget-backed requirements are delegated to the
    Winget package checker.

    For command-backed requirements with a PackageId, a missing command is also
    checked against Winget. If Winget reports the package as installed while
    the command cannot be found, the installation is classified as broken
    rather than missing and automatic remediation is suppressed.

    Each requirement ultimately produces a normalized envcheck result.
#>
function Test-SoftwareRequirements {
    param(
        [object[]]$Software = @()
    )

    if ($Software.Count -eq 0) {
        return
    }

    Write-Section -Name 'Software'

    foreach ($item in $Software) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default 'Unnamed software'

        $expectedVersion = Get-ConfigValue `
            -Object $item `
            -Name 'Version' `
            -Default ''

        $versionArguments = @(
            Get-ConfigValue `
                -Object $item `
                -Name 'VersionArguments' `
                -Default @('--version')
        )

        $versionPattern = Get-ConfigValue `
            -Object $item `
            -Name 'VersionPattern' `
            -Default ''

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        $packageId = Get-ConfigValue `
            -Object $item `
            -Name 'PackageId' `
            -Default ''

        $failureStatus = if ($required) {
            'FAIL'
        }
        else {
            'WARN'
        }

        # --------------------------------------------------------------------
        # Validate configuration contract and detection strategy
        # --------------------------------------------------------------------

        $configCheck = Test-SoftwareRequirementConfig `
            -Software $item

        if (-not $configCheck.Success) {
            $displayName = if ($name -is [string] -and -not [string]::IsNullOrWhiteSpace($name)) {
                $name
            }
            else {
                'Unnamed software'
            }

            $requiredFlag = if ($required -is [bool]) {
                $required
            }
            else {
                $true
            }

            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Software' `
                -Name $displayName `
                -Message $configCheck.Message `
                -Required $requiredFlag `
                -FailureKind 'Configuration'

            continue
        }

        # --------------------------------------------------------------------
        # Package-only requirements have their own detection path
        # --------------------------------------------------------------------

        if ($configCheck.Strategy -eq 'Package') {
            Test-PackageRequirement `
                -Software $item `
                -Name $name `
                -Required $required

            continue
        }

        # --------------------------------------------------------------------
        # Locate Command-, Service-, or Path-backed software
        # --------------------------------------------------------------------

        $discovery = Resolve-SoftwareExecutable `
            -Software $item

        if (-not $discovery.Success) {

            # ----------------------------------------------------------------
            # Detect an inconsistent Command/Winget installation state.
            #
            # Example:
            #
            #   Get-Command node
            #       -> missing
            #
            #   winget list --id OpenJS.NodeJS.18
            #       -> installed
            #
            # In this state, the executable cannot be used even though
            # Winget considers its package installed. Treat this as a broken
            # installation instead of attempting normal bootstrap remediation.
            # ----------------------------------------------------------------

            $hasWingetRemediation = (
                $configCheck.Strategy -eq 'Command' -and
                $null -ne $packageId -and
                $packageId.Length -gt 0
            )

            if (
                $discovery.FailureKind -eq 'Missing' -and
                $hasWingetRemediation
            ) {
                $package = Get-InstalledWingetPackage `
                    -PackageId $packageId

                if (
                    $package.Success -and
                    $package.Installed
                ) {
                    $installedVersion = if (
                        $null -ne $package.Version -and
                        $package.Version.Length -gt 0
                    ) {
                        $package.Version
                    }
                    else {
                        'unknown version'
                    }

                    $message = (
                        "{0} Winget reports package '{1}' version {2} " +
                        'as installed, but its command cannot be found. ' +
                        'The installation appears incomplete or damaged; ' +
                        'automatic bootstrap has been disabled.'
                    ) -f
                    $discovery.Message,
                    $packageId,
                    $installedVersion

                    Add-CheckResult `
                        -Status $failureStatus `
                        -Category 'Software' `
                        -Name $name `
                        -Message $message `
                        -Required $required `
                        -PackageId '' `
                        -ExpectedVersion $expectedVersion `
                        -FailureKind 'BrokenInstallation'

                    continue
                }
            }

            # ----------------------------------------------------------------
            # Normal missing-software failure.
            #
            # Retain PackageId so genuinely missing software remains eligible
            # for remediation through -Bootstrap.
            # ----------------------------------------------------------------

            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message $discovery.Message `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind $discovery.FailureKind

            continue
        }

        # --------------------------------------------------------------------
        # Separate presence detection from version validation
        # --------------------------------------------------------------------

        $hasExpectedVersion = (
            $null -ne $expectedVersion -and
            $expectedVersion.Length -gt 0
        )

        if (-not $hasExpectedVersion) {
            $serviceState = Test-RequiredServiceState `
                -Software $item `
                -DiscoveryResult $discovery

            if (-not $serviceState.Success) {
                Add-CheckResult `
                    -Status $failureStatus `
                    -Category 'Software' `
                    -Name $name `
                    -Message $serviceState.Message `
                    -Required $required `
                    -PackageId $packageId `
                    -FailureKind 'ServiceState'

                continue
            }

            $message = "Found ($($discovery.Executable))"
            if (
                $serviceState.Applicable -and
                $serviceState.Message.Length -gt 0
            ) {
                $message += "; $($serviceState.Message)"
            }

            Add-CheckResult `
                -Status 'PASS' `
                -Category 'Software' `
                -Name $name `
                -Message $message `
                -Required $required `
                -PackageId $packageId

            continue
        }

        # --------------------------------------------------------------------
        # Determine the installed version
        # --------------------------------------------------------------------

        $versionResult = Get-InstalledVersion `
            -Command $discovery.Executable `
            -Arguments $versionArguments `
            -VersionPattern $versionPattern

        if (-not $versionResult.Success) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message "Found, but version could not be detected: $($versionResult.Output)" `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind 'VersionDetection'

            continue
        }

        # --------------------------------------------------------------------
        # Compare the installed version against the configured requirement
        # --------------------------------------------------------------------

        $versionMatches = Test-VersionMatch `
            -Actual $versionResult.Version `
            -Expected $expectedVersion

        if (-not $versionMatches) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message "Expected $expectedVersion; found $($versionResult.Version)." `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind 'VersionMismatch'

            continue
        }

        # --------------------------------------------------------------------
        # Check runtime state for service-backed software
        # --------------------------------------------------------------------

        $serviceState = Test-RequiredServiceState `
            -Software $item `
            -DiscoveryResult $discovery

        if (-not $serviceState.Success) {
            $message = (
                'Version {0} detected, but {1}' -f
                $versionResult.Version,
                $serviceState.Message
            )

            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message $message `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind 'ServiceState'

            continue
        }

        # --------------------------------------------------------------------
        # Requirement satisfied
        # --------------------------------------------------------------------

        $message = "$($versionResult.Version) (expected $expectedVersion)"

        if (
            $serviceState.Applicable -and
            $serviceState.Message.Length -gt 0
        ) {
            $message += "; $($serviceState.Message)"
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Software' `
            -Name $name `
            -Message $message `
            -Required $required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion
    }
}
