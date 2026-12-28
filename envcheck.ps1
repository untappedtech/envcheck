<#
.SYNOPSIS
    Checks whether the current machine satisfies a project's development
    environment requirements, or compares two .env configuration files.

.DESCRIPTION
    Thin CLI wrapper around the EnvCheck PowerShell module (EnvCheck/EnvCheck.psd1).

    By default, envcheck validates:
      - Installed software
      - Software versions
      - Environment variables
      - Required files
      - TCP connectivity

    When -Bootstrap is specified, missing software with a configured Winget
    package can optionally be installed.

    When -CompareEnvA and -CompareEnvB are specified, envcheck performs a
    read-only side-by-side .env comparison with values masked by default.

.PARAMETER Config
    Optional path to an envcheck JSON configuration file.

    If omitted, envcheck looks for:

        .\envcheck.json

    If that file does not exist, the embedded configuration is used.

.PARAMETER Bootstrap
    Enables optional Winget remediation for missing software.

    This does not automatically install anything. Each installation is
    prompted unless -Yes is also specified.

.PARAMETER Yes
    Automatically accepts configured Winget installations.

    Has no effect unless -Bootstrap is also specified.

.PARAMETER NonInteractive
    Prevents envcheck from prompting for input.

    When combined with -Bootstrap without -Yes, installations are skipped.

.PARAMETER CompareEnvA
    Path to the first .env configuration file (Environment A) for comparison
    and drift detection mode. Must be used with -CompareEnvB.

.PARAMETER CompareEnvB
    Path to the second .env configuration file (Environment B) for comparison
    and drift detection mode. Must be used with -CompareEnvA.

.PARAMETER CompareFilter
    Optional category filter(s) for displayed rows in .env comparison mode.
    Valid values: All, MissingFromA, MissingFromB, Different, EmptyVsPopulated,
    Identical. Defaults to All.

.PARAMETER RevealKeys
    Optional list of exact variable names whose values may be revealed in
    .env comparison mode. All other values remain masked as ********.

.EXAMPLE
    .\envcheck.ps1

.EXAMPLE
    .\envcheck.ps1 -Config .\envcheck.json

.EXAMPLE
    .\envcheck.ps1 -Bootstrap

.EXAMPLE
    .\envcheck.ps1 -Bootstrap -Yes

.EXAMPLE
    .\envcheck.ps1 -Bootstrap -NonInteractive -Yes

.EXAMPLE
    .\envcheck.ps1 -CompareEnvA .\.env.dev -CompareEnvB .\.env.prod

.EXAMPLE
    .\envcheck.ps1 -CompareEnvA .\.env.dev -CompareEnvB .\.env.prod -CompareFilter Different,MissingFromB

.EXAMPLE
    .\envcheck.ps1 -CompareEnvA .\.env.dev -CompareEnvB .\.env.prod -RevealKeys APP_ENV
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Config,
    [switch]$Bootstrap,
    [switch]$Yes,
    [switch]$NonInteractive,
    [string]$CompareEnvA,
    [string]$CompareEnvB,
    [ValidateSet('All', 'MissingFromA', 'MissingFromB', 'Different', 'EmptyVsPopulated', 'Identical')]
    [string[]]$CompareFilter = @('All'),
    [string[]]$RevealKeys = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $moduleManifest = Join-Path -Path $PSScriptRoot -ChildPath 'EnvCheck\EnvCheck.psd1'
    Import-Module -Name $moduleManifest -Force -ErrorAction Stop

    $hasCompareA = -not [string]::IsNullOrWhiteSpace($CompareEnvA)
    $hasCompareB = -not [string]::IsNullOrWhiteSpace($CompareEnvB)

    if ($hasCompareA -or $hasCompareB) {
        if (-not ($hasCompareA -and $hasCompareB)) {
            throw 'Both -CompareEnvA and -CompareEnvB must be specified to compare environment configurations.'
        }

        if ($Bootstrap) {
            Write-Warning '-Bootstrap has no effect in .env comparison mode.'
        }

        $comparison = Compare-EnvCheckEnvironment `
            -EnvA $CompareEnvA `
            -EnvB $CompareEnvB `
            -Filter $CompareFilter `
            -RevealKeys $RevealKeys

        if ($comparison.HasDrift) {
            exit 1
        }

        exit 0
    }

    $result = Invoke-EnvCheck `
        -Config $Config `
        -Bootstrap:$Bootstrap `
        -Yes:$Yes `
        -NonInteractive:$NonInteractive

    if ($result.Failed -gt 0) {
        exit 1
    }

    exit 0
}
catch {
    Write-Host ''
    Write-Host "envcheck error: $($_.Exception.Message)" -ForegroundColor Red

    exit 2
}
