<#
.SYNOPSIS
    Writes the final envcheck validation summary.

.DESCRIPTION
    Counts accumulated PASS, WARN, and FAIL results and displays the totals.

    When bootstrap is not active, also indicates when one or more failed
    requirements have Winget remediation available.

    Returns the number of failed checks for use by the script's exit logic.
#>
function Write-EnvCheckSummary {
    param(
        [switch]$Bootstrap
    )

    $passed = @(
        $script:Results |
            Where-Object {
                $_.Status -eq 'PASS'
            }
    ).Count

    $warnings = @(
        $script:Results |
            Where-Object {
                $_.Status -eq 'WARN'
            }
    ).Count

    $failed = @(
        $script:Results |
            Where-Object {
                $_.Status -eq 'FAIL'
            }
    ).Count

    Write-Section -Name 'Summary'

    Write-Host "$passed passed" -ForegroundColor Green
    Write-Host "$warnings warnings" -ForegroundColor Yellow

    if ($failed -gt 0) {
        Write-Host "$failed failed" -ForegroundColor Red
    }
    else {
        Write-Host "$failed failed" -ForegroundColor Green
    }

    $remediationAvailable = @(
        $script:Results |
            Where-Object {
                $_.FailureKind -eq 'Missing' -and
                $_.PackageId.Length -gt 0
            }
    ).Count -gt 0

    if (-not $Bootstrap -and $remediationAvailable) {
        Write-Host ''

        Write-Host 'Winget remediation is available. Run envcheck again with -Bootstrap to review installations.' `
            -ForegroundColor Cyan
    }

    return $failed
}
