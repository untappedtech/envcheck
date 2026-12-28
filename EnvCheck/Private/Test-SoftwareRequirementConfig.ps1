<#
.SYNOPSIS
    Validates a single software requirement against the configuration contract.
#>
function Test-SoftwareRequirementConfig {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Software
    )

    $errors = @(Get-SoftwareRequirementErrors -Software $Software -Location 'Software')
    if ($errors.Count -gt 0) {
        return [pscustomobject]@{
            Success  = $false
            Strategy = ''
            Message  = ($errors -join ' ')
        }
    }

    $detection = Get-SoftwareDetectionStrategy -Software $Software
    return [pscustomobject]@{
        Success  = $true
        Strategy = $detection.Strategy
        Message  = ''
    }
}
