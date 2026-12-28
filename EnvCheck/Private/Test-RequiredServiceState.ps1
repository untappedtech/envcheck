<#
.SYNOPSIS
    Validates the required runtime state of a service-backed requirement.

.DESCRIPTION
    Checks whether software discovered through the Service strategy satisfies
    its MustBeRunning requirement.

    MustBeRunning defaults to true. The check is not applicable to software
    discovered through Command or package-only detection.
#>
function Test-RequiredServiceState {
    param(
        [Parameter(Mandatory)]
        [object]$Software,

        [Parameter(Mandatory)]
        [object]$DiscoveryResult
    )

    if ($DiscoveryResult.Strategy -ne 'Service') {
        return [pscustomobject]@{
            Applicable = $false
            Success    = $true
            Message    = ''
        }
    }

    $mustBeRunning = Get-ConfigValue `
        -Object $Software `
        -Name 'MustBeRunning' `
        -Default $true

    if (-not $mustBeRunning) {
        return [pscustomobject]@{
            Applicable = $true
            Success    = $true
            Message    = ''
        }
    }

    if ($null -eq $DiscoveryResult.Service) {
        return [pscustomobject]@{
            Applicable = $true
            Success    = $false
            Message    = 'The configured service was not found.'
        }
    }

    if ($DiscoveryResult.Service.Status -ne 'Running') {
        return [pscustomobject]@{
            Applicable = $true
            Success    = $false
            Message    = "Service is $($DiscoveryResult.Service.Status); expected Running."
        }
    }

    return [pscustomobject]@{
        Applicable = $true
        Success    = $true
        Message    = 'Service is running.'
    }
}
