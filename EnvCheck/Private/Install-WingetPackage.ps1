<#
.SYNOPSIS
    Installs a configured package using Winget.

.DESCRIPTION
    Builds and executes the Winget installation command represented by an
    envcheck result.

    Uses exact package IDs and configured package sources. When -Yes is supplied,
    installation is silent/non-interactive and required Winget agreements are
    accepted automatically. Otherwise Winget remains interactive.

    Returns true when Winget exits successfully and false otherwise.
#>
function Install-WingetPackage {
    param(
        [Parameter(Mandatory)]
        [object]$Result,

        [switch]$Yes
    )

    $winget = Get-WingetCommand

    if ($null -eq $winget) {
        Write-Host 'FAIL  Winget is unavailable.' -ForegroundColor Red
        return $false
    }

    $arguments = @(
        'install'
        '--id'
        $Result.PackageId
        '--exact'
        '--source'
        $script:DefaultWingetSource
    )

    # -Yes authorizes unattended installation and automatic acceptance of
    # Winget source and package agreements. Without -Yes, Winget and the
    # underlying installer remain interactive and present agreements directly
    # to the user.
    if ($Yes) {
        $arguments += @(
            '--accept-source-agreements'
            '--accept-package-agreements'
            '--disable-interactivity'
            '--silent'
        )
    }

    Write-Host ''
    Write-Host "Installing $($Result.Name)..." -ForegroundColor Cyan

    & $winget.Source @arguments

    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0) {
        Write-Host "FAIL  Winget exited with code $exitCode while installing $($Result.Name)." `
            -ForegroundColor Red

        return $false
    }

    Write-Host "PASS  Winget completed installation of $($Result.Name)." `
        -ForegroundColor Green

    return $true
}
