<#
.SYNOPSIS
    Offers remediation for missing Winget-managed software.

.DESCRIPTION
    Processes failed software checks that are classified as Missing and have
    an associated Winget package.

    Installation requires user consent unless -Yes was specified.

    Version mismatches are reported but intentionally not remediated in V0.1.
    Packages are processed in configuration/result order.
#>
function Invoke-EnvCheckBootstrap {
    param(
        [switch]$Yes,

        [switch]$NonInteractive
    )

    Write-Section -Name 'Bootstrap'

    $missingSoftware = @(
        $script:Results |
            Where-Object {
                $_.Status -ne 'PASS' -and
                $_.FailureKind -eq 'Missing' -and
                $_.PackageId.Length -gt 0
            }
    )

    $versionMismatches = @(
        $script:Results |
            Where-Object {
                $_.FailureKind -eq 'VersionMismatch' -and
                $_.PackageId.Length -gt 0
            }
    )

    foreach ($result in $versionMismatches) {
        $message = "SKIP  $($result.Name): version mismatch remediation is disabled in V0.1."
        Write-Host $message -ForegroundColor Yellow
    }

    if ($missingSoftware.Count -eq 0) {
        Write-Host 'No missing Winget-managed software can be installed.' `
            -ForegroundColor DarkGray

        return
    }

    $wingetCommand = Get-Command `
        -Name 'winget' `
        -ErrorAction SilentlyContinue

    if ($null -eq $wingetCommand) {
        Write-Host 'FAIL  Winget is unavailable. Configured packages cannot be installed.' `
            -ForegroundColor Red

        return
    }

    foreach ($result in $missingSoftware) {
        $approved = Request-InstallationConsent `
            -Name $result.Name `
            -PackageId $result.PackageId `
            -Yes:$Yes `
            -NonInteractive:$NonInteractive

        if (-not $approved) {
            Write-Host "SKIP  $($result.Name) was not installed." `
                -ForegroundColor Yellow

            continue
        }

        Install-WingetPackage -Result $result -Yes:$Yes | Out-Null
    }

    Write-Host ''

    Write-Host 'Re-run envcheck so a new process can observe PATH and other environment changes.' `
        -ForegroundColor Cyan
}
