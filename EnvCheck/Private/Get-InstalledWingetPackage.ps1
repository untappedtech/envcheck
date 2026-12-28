<#
.SYNOPSIS
    Determines whether a Winget package is installed.

.DESCRIPTION
    Queries Winget for an exact package ID and returns a structured result
    describing whether the package is installed.

    When possible, the installed version is extracted from Winget's output
    using the common envcheck version-normalization logic.
#>
function Get-InstalledWingetPackage {
    param(
        [Parameter(Mandatory)]
        [string]$PackageId
    )

    $winget = Get-WingetCommand

    if ($null -eq $winget) {
        return [pscustomobject]@{
            Success     = $false
            Installed   = $false
            PackageId   = $PackageId
            Version     = ''
            FailureKind = 'WingetUnavailable'
            Message     = 'Winget is not available.'
        }
    }

    $arguments = @(
        'list'
        '--id'
        $PackageId
        '--exact'
        '--source'
        $script:DefaultWingetSource
    )

    $output = ( & $winget.Source @arguments 2>&1 | Out-String ).Trim()

    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0) {
        return [pscustomobject]@{
            Success     = $true
            Installed   = $false
            PackageId   = $PackageId
            Version     = ''
            FailureKind = 'Missing'
            Message     = "Winget package '$PackageId' is not installed."
        }
    }

    $matchingLine = $output `
        -split "`r?`n" |
        Where-Object {
            $_ -match [regex]::Escape($PackageId)
        } |
        Select-Object -First 1

    if ($null -eq $matchingLine) {
        return [pscustomobject]@{
            Success     = $true
            Installed   = $false
            PackageId   = $PackageId
            Version     = ''
            FailureKind = 'Missing'
            Message     = "Winget package '$PackageId' is not installed."
        }
    }

    $version = Get-NormalizedVersion `
        -Text $matchingLine

    if ($null -eq $version) {
        $version = ''
    }

    return [pscustomobject]@{
        Success     = $true
        Installed   = $true
        PackageId   = $PackageId
        Version     = $version
        FailureKind = ''
        Message     = 'Installed.'
    }
}
