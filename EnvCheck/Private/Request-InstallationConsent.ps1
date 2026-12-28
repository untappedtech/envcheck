<#
.SYNOPSIS
    Determines whether a proposed software installation is authorized.

.DESCRIPTION
    Returns true immediately when -Yes is specified.

    In interactive mode, prompts the user before installation. In
    non-interactive mode, returns false unless -Yes has explicitly authorized
    installation.

    This function provides the consent boundary between validation and
    machine-changing remediation.
#>
function Request-InstallationConsent {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$PackageId,

        [switch]$Yes,

        [switch]$NonInteractive
    )

    if ($Yes) {
        return $true
    }

    if ($NonInteractive) {
        return $false
    }

    Write-Host ''
    Write-Host "Package: $PackageId" -ForegroundColor DarkGray

    $answer = Read-Host "Install $Name using Winget? [y/N]"

    return $answer -match '^(?i:y|yes)$'
}
